// Age of Mythology: Retold's helper: everything the launcher and MackyStore ask for. It answers with macky::steps lines
// (macky-core, step_lines.hpp) on stdout and stops cleanly on SIGTERM, keeping what is done.
//   scan | check <folder>   the copies on this Mac, or one: {"result":"copy",...}
//   steps                   what is missing, without doing anything
//   prepare                 does it, step by step
//   install_tools           opens Apple's installer of the Command Line Tools
//   play                    becomes the game
//   failure <crash|step> <where> <code> [<log> [<detail>]] | send_reports   only with the player's yes (macky/reports.hpp)
//   settings | set <fullscreen|surround|share|reports|log|setup|language|root|update_channel> <value> | texts <locale folder> | art [folder] | report <log> <zip>
//
// MACKY_AOM_STATE (another folder than Application Support) and MACKY_AOM_GAME (the copy's folder) are for tests.
#import <Foundation/Foundation.h>

#include "macky/app_update.hpp"
#include "macky/copy_check.hpp"
#include "macky/d3d12/graphics_step.hpp"
#include "macky/formats/bar.hpp"
#include "macky/formats/dxbc.hpp"
#include "macky/game_launch.hpp"
#include "macky/image_snapshot.hpp"
#include "macky/install.hpp"
#include "macky/launcher_helper.hpp"
#include "macky/locale.hpp"
#include "macky/prepare_x64.hpp"
#include "macky/reports.hpp"
#include "macky/shared_cache.hpp"
#include "macky/steam_bridge/steam_bridge.hpp"
#include "macky/window_layer.hpp"

#include <sys/sysctl.h>
#include <unistd.h>

#include <algorithm>
#include <chrono>
#include <cstdio>
#include <cstdlib>
#include <filesystem>
#include <fstream>

namespace fs = std::filesystem;
namespace steps = macky::steps;
namespace copies = macky::copies;

namespace {

constexpr uint32_t kSteamApp = 1934680;
constexpr const char* kShaders = "/game/render/ShaderCacheDX12.bar";
// The DLLs of the copy the game spends time in (docs/build-on-another-mac.md).
constexpr const char* kLibraries[] = {"ucrtbase", "fmod", "fmodstudio", "libHttpClient.Win32", "PlayFabCore.Win32", "PlayFabServices.Win32", "PartyWin"};
// The shared cache of every MackyGames game (macky-core, infra/cache-worker) and the key its seeds are signed with.
constexpr const char* kSharedCache = "https://macky-cache.mackygames.workers.dev";
constexpr const char* kSeedPublicKeyHex = "82898c3481bd460fc1abd2ff06d8f6a2bd39dc8e52eac821bff8788dd03ea859";
// Raise it when what a capture has to contain changes.
constexpr const char* kCaptureVersion = "1";

steps::Writer out;

std::string Env(const char* name) {
    const char* v = std::getenv(name);
    return v ? v : "";
}
// <app>/Contents, from <app>/Contents/Helpers/aom_launcher_helper.
std::string App() {
    static const std::string app = fs::weakly_canonical(NSProcessInfo.processInfo.arguments[0].UTF8String).parent_path().parent_path().string();
    return app;
}
std::string State() {
    static const std::string dir = [] {
        std::string d = Env("MACKY_AOM_STATE");
        if (d.empty()) d = macky::game::StateDir(macky::game::HomeDir(), "AoMRetold");
        std::error_code ec;
        fs::create_directories(d + "/prepare", ec);
        return d;
    }();
    return dir;
}
std::string ReadFile(const std::string& path) {
    std::ifstream in(path, std::ios::binary);
    return std::string((std::istreambuf_iterator<char>(in)), {});
}

// ---- The player's copy ----

copies::Rules CopyRules() {
    copies::Rules rules;
    rules.exe = "AoMRT_s.exe";
    rules.steam_app = kSteamApp;
    rules.versions = copies::ParseVersions(ReadFile(App() + "/Resources/exe_sha256.txt"));
    rules.needed = {"game/data/Data.bar", "game/ui/UI.bar", kShaders + 1, "steam_api64.dll"};
    for (const char* dll : kLibraries) rules.needed.push_back(std::string(dll) + ".dll");
    return rules;
}
// The folder the player chose, or Steam's. Steam's own answer counts for its folder: it says when it is updating it.
copies::Report CopyIn(const std::string& folder) {
    const copies::Report steam = copies::FindInSteam(CopyRules());
    return folder.empty() || folder == steam.root ? steam : copies::Check(folder, CopyRules());
}
const copies::Report& Copy() {
    static const copies::Report copy = CopyIn(Env("MACKY_AOM_GAME").empty() ? macky::helper::Value(State(), "root") : Env("MACKY_AOM_GAME"));
    return copy;
}
std::string Exe() { return Copy().root + "/AoMRT_s.exe"; }
std::string Snapshot() { return macky::DecryptedSnapshotPath(State(), Copy().exe_sha256); }
std::string ShaderCache() { return State() + "/shader_cache"; }
std::string PipelineList() { return App() + "/Resources/pso_list_d3d12.tsv"; }

bool SteamIsOpen() {
    int mib[3] = {CTL_KERN, KERN_PROC, KERN_PROC_ALL};
    size_t len = 0;
    if (::sysctl(mib, 3, nullptr, &len, nullptr, 0) != 0) return false;
    std::vector<char> buf(len + 16 * sizeof(kinfo_proc));
    len = buf.size();
    if (::sysctl(mib, 3, buf.data(), &len, nullptr, 0) != 0) return false;
    const auto* p = reinterpret_cast<const kinfo_proc*>(buf.data());
    for (size_t i = 0; i < len / sizeof(kinfo_proc); ++i)
        if (std::string(p[i].kp_proc.p_comm) == "steam_osx") return true;
    return false;
}

// ---- Steps ----

macky::prepare::X64Options Translation(bool libraries) {
    macky::prepare::X64Options o;
    o.helper_path = App() + "/Helpers/macky_recomp";
    o.modules_dir = State() + "/modules";
    o.work_dir = State() + "/prepare/work";
    if (libraries)
        for (const char* dll : kLibraries) o.sources.push_back({Copy().root + "/" + dll + ".dll", true, ""});
    else
        o.sources.push_back({Exe(), false, Snapshot()});
    return o;
}

// What the game needs to run, the same for the capture and for playing.
std::vector<std::string> GameEnv(const std::string& profile) {
    return {"MACKY_AOM_EXE=" + Exe(),
            "MACKY_X64_AOM_PROFILE=" + profile,
            "MACKY_X64_DLL_MODULES=" + State() + "/modules",
            "MACKY_X64_SHADER_CACHE=" + ShaderCache(),
            "MACKY_METALLIB=" + App() + "/Resources/macky_basic.metallib",
            "MACKY_DXC_LIB=" + App() + "/Frameworks/libdxcompiler.dylib",
            "MACKY_X64_AOM_D3D12=1",
            "MACKY_X64_AOM_STEPS=1000000000000000000",
            "MACKY_MSGBOX=ok",
            "SteamAppId=" + std::to_string(kSteamApp)};
}

// About 65 % of the exe is encrypted on disk and the game decrypts it by itself while it starts. This starts it without
// a window, with its real licence check, on a profile of its own that is thrown away.
steps::Step CaptureStep() {
    steps::Step s;
    s.name = "capture";
    s.key = [] { return Copy().exe_sha256 + " " + kCaptureVersion; };
    s.present = [] {
        macky::ImageSnapshot snap;
        return macky::ReadImageSnapshot(Snapshot(), &snap);
    };
    s.run = [](const steps::Report& report) {
        report(0, 100, "");
        if (!SteamIsOpen()) return steps::StepEnd::Fail("store_closed");
        const std::string folder = State() + "/prepare/capture", part = folder + "/snapshot";
        const std::string log_path = State() + "/prepare/capture.log";
        std::error_code ec;
        fs::remove_all(folder, ec);
        fs::create_directories(folder, ec);
        auto env = GameEnv(folder + "/profile");
        env.push_back("MACKY_X64_CAPTURE=" + part);
        const auto t0 = std::chrono::steady_clock::now();
        // AoM decrypts ~42.76 MB of code before its first frame, then X64CodeCapture waits 20 s (settle) to finish.
        constexpr double kExpectedBytes = 42'800'000.0;
        constexpr double kSettleSeconds = 20.0;
        std::streamoff log_offset = 0;
        double drawn_since = -1.0;
        uint64_t last_pct = 0;
        auto tick = [&] {
            std::ifstream in(log_path, std::ios::binary);
            if (!in) return;
            in.seekg(0, std::ios::end);
            const std::streamoff size = in.tellg();
            if (size <= log_offset) return;
            in.seekg(log_offset, std::ios::beg);
            std::string chunk(static_cast<size_t>(size - log_offset), '\0');
            if (!in.read(chunk.data(), static_cast<std::streamsize>(chunk.size()))) return;
            const size_t last_nl = chunk.rfind('\n');
            if (last_nl == std::string::npos) return;
            log_offset += static_cast<std::streamoff>(last_nl + 1);
            size_t pos = 0;
            uint64_t pct = last_pct;
            while (pos <= last_nl) {
                const size_t nl = chunk.find('\n', pos);
                const std::string line = chunk.substr(pos, nl - pos);
                pos = nl + 1;
                double secs = 0;
                unsigned long long bytes = 0;
                int consumed = 0;
                if (std::sscanf(line.c_str(), "[capture] %lf s: %llu bytes%n", &secs, &bytes, &consumed) != 2 || consumed <= 0)
                    continue;
                const bool drawn = line.compare(static_cast<size_t>(consumed), 7, ", drawn") == 0;
                uint64_t candidate = 0;
                if (drawn) {
                    if (drawn_since < 0.0) drawn_since = secs;
                    const double settle = std::clamp((secs - drawn_since) / kSettleSeconds, 0.0, 1.0);
                    candidate = 80 + static_cast<uint64_t>(settle * 18.0);
                } else if (bytes > 0) {
                    const double ratio = std::clamp(static_cast<double>(bytes) / kExpectedBytes, 0.0, 1.0);
                    candidate = std::clamp<uint64_t>(static_cast<uint64_t>(ratio * 80.0), 1, 80);
                }
                if (candidate > pct) pct = candidate;
            }
            if (pct > last_pct) {
                last_pct = pct;
                report(last_pct, 100, "");
            }
        };
        const int status = macky::helper::RunProgram({App() + "/MacOS/AoMRetold", "aom"}, env, log_path, tick);
        if (steps::StopRequested()) return fs::remove_all(folder, ec), steps::StepEnd::Stop();
        macky::ImageSnapshot snap;
        std::string error;
        const bool whole = macky::ReadImageSnapshot(part, &snap, &error);
        if (whole) {
            fs::create_directories(fs::path(Snapshot()).parent_path(), ec);
            fs::rename(part, Snapshot(), ec);
        }
        fs::remove_all(folder, ec);
        if (whole && fs::exists(Snapshot())) return steps::StepEnd::Ok();
        // Without its licence the game closes by itself in the first minute.
        if (!SteamIsOpen() || std::chrono::steady_clock::now() - t0 < std::chrono::seconds(60)) return steps::StepEnd::Fail("store_closed");
        return steps::StepEnd::Fail("capture_failed", "exit " + std::to_string(status));
    };
    return s;
}

// The shaders of the copy's own archive, for the pipelines of the app's list.
bool ShadersOfTheCopy(const macky::d3d12::DxilSourceStore& store, std::string* error) {
    macky::formats::Bar bar;
    if (!bar.Open(Copy().root + kShaders, error)) return false;
    for (const auto& entry : bar.Entries()) {
        if (steps::StopRequested()) return *error = "stopped", false;
        const std::string name = entry.NormalizedName();
        std::vector<uint8_t> bytes;
        macky::formats::Hlslc shader;
        if (name.size() < 6 || name.compare(name.size() - 6, 6, ".hlslc") != 0) continue;
        if (!bar.Read(entry, bytes, error) || !macky::formats::ParseHlslc(bytes, shader, error)) continue;
        if (!store.PutShader(macky::d3d12::DxilContentHash(shader.dxbc.data(), shader.dxbc.size()), shader.dxbc.data(), shader.dxbc.size()))
            return *error = name, false;
    }
    return true;
}

steps::StepList Steps() {
    using macky::prepare::X64Stale;
    steps::StepList list(State() + "/prepare");
    // Measured: 4.9 GB of parts and a 1.6 GB module for the exe, 0.5 GB for the rest. Only what is missing counts.
    steps::Step copy = copies::InPlaceStep([] { return Copy(); }, [] {
        const bool translated = Copy().state == copies::State::Ok && X64Stale(Translation(false)).empty();
        return std::vector<copies::Need>{{State(), translated ? 500'000'000ull : 7'500'000'000ull}};
    });
    // Prepared from MackyStore, where nobody chose a folder: the launcher opens on Play.
    copy.run = [check = copy.run](const steps::Report& report) {
        const steps::StepEnd end = check(report);
        if (Copy().state == copies::State::Ok && macky::helper::Value(State(), "root").empty())
            macky::helper::SetValue(State(), "root", Copy().root), macky::helper::SetValue(State(), "setup", "1");
        return end;
    };
    list.Add(std::move(copy));
    list.Add(macky::helper::ToolsStep());
    list.Add(macky::d3d12::ConverterStep());
    list.Add(macky::helper::SteamClientStep(/*require_64bit=*/true));
    steps::Step libraries = macky::prepare::X64TranslateStep(Translation(true));
    libraries.name = "libraries";  // before the capture: with them the game starts sooner
    list.Add(std::move(libraries));
    list.Add(CaptureStep());
    list.Add(macky::prepare::X64TranslateStep(Translation(false)));
    macky::d3d12::GraphicsStepOptions g;
    g.cache_dir = ShaderCache();
    g.seed_list = PipelineList();
    g.sources_key = [] { return macky::prepare::Sha256FileHex(Copy().root + kShaders); };
    g.sources = ShadersOfTheCopy;
    list.Add(macky::d3d12::GraphicsStep(std::move(g)));
    return list;
}

// ---- Playing ----

int Play() {
    if (!Steps().Pending().empty()) return out.Failed("play", "not_ready"), static_cast<int>(macky::helper::PlayRefused::NotReady);
    if (!SteamIsOpen()) return out.Failed("play", "store_closed"), static_cast<int>(macky::helper::PlayRefused::StoreClosed);
    auto env = GameEnv(State() + "/profile");
    env.push_back("MACKY_X64_AOM_WINDOW=1");
    env.push_back("MACKY_X64_AOM_STATE=" + State());
    // On closing, the game sends the pipelines it learned if the player said yes (macky/shared_cache.hpp).
    env.push_back(std::string("MACKY_X64_CACHE_URL=") + kSharedCache);
    env.push_back(std::string("MACKY_X64_SEED_KEY=") + kSeedPublicKeyHex);
    env.push_back("MACKY_X64_PSO_LIST=" + PipelineList());
    env.push_back("MACKY_STEAM_INVITES=1");  // invitations sent from a lobby reach the friend
    if (macky::helper::Value(State(), "surround") == "0") env.push_back("MACKY_AUDIO_ESPACIAL=0");
    env.push_back("MACKY_X64_NATIVE=" + macky::prepare::X64ModulePath(Translation(false), {Exe(), false, Snapshot()}));
    if (const std::string sign_in = App() + "/MacOS/XboxSignIn"; fs::exists(sign_in)) {
        // The window the game asks for to sign in, and the session it keeps (never in the profile: it is copied for tests).
        env.push_back("MACKY_X64_CHILD_PROGRAMS=TestWebClient.exe=" + sign_in + ";WebClient.exe=" + sign_in);
        env.push_back("MACKY_X64_CREDENTIALS=" + State() + "/account/credentials.bin");
    }
    for (const auto& e : env) ::setenv(e.substr(0, e.find('=')).c_str(), e.substr(e.find('=') + 1).c_str(), 1);
    const std::string game = App() + "/MacOS/AoMRetold";
    ::execl(game.c_str(), game.c_str(), "aom", nullptr);
    return out.Failed("play", "cannot_start"), 1;
}

// ---- Settings and texts ----

const std::vector<std::string> kLanguages = {"en", "es",      "es-MX",   "fr", "de", "it", "nl", "pt-BR", "pt-PT", "pl", "ru", "sv", "nb", "da",
                                             "fi", "cs", "hu", "ja", "ko", "zh-Hans", "zh-Hant", "th", "el", "hi",    "ms",    "tr", "vi"};

macky::locale::Resolution Language() {
    auto r = macky::locale::Resolve(macky::locale::SystemPreferredLanguages(), kLanguages, macky::locale::ReadSavedLanguage(State()));
    if (r.code.empty()) r.code = r.suggested.empty() ? "en" : r.suggested;
    return r;
}
int Settings() {
    const auto language = Language();
    const auto value = [](const char* key) { return macky::helper::Value(State(), key); };
    const auto share = macky::shared_cache::ReadConsent(State());
    const std::string app = fs::path(App()).parent_path().string();
    out.Line(steps::Object().Text("result", "settings").Flag("fullscreen", macky::ReadRememberedFullscreen(State()) == 1)
                 .Flag("surround", value("surround") != "0").Flag("log", value("log") != "0")
                 .Flag("setup", value("setup") == "1").Flag("share", share == macky::shared_cache::Consent::Yes)
                 .Flag("share_asked", share != macky::shared_cache::Consent::Unknown)
                 .Flag("reports", macky::reports::Enabled(State())).Text("last_report", macky::reports::LastSent(State()))
                 .Text("update_channel", macky::update::ChannelName(macky::update::ReadChannel(State(), macky::update::DefaultChannel(app))))
                 .Flag("updates_enabled", macky::update::Configured(app))
                 .Text("root", value("root")).Text("language", language.code)
                 .Text("language_choice", language.source == "saved" ? language.code : "").Text("state_dir", State()));
    return 0;
}
int Set(const std::string& key, const std::string& value) {
    std::error_code ec;
    const bool yes_or_no = (key == "surround" || key == "log" || key == "setup") && (value == "0" || value == "1");
    const bool ok = key == "language" ? (value.empty() ? (fs::remove(State() + "/idioma.cfg", ec), !ec) : macky::locale::WriteSavedLanguage(State(), value))
                  : key == "fullscreen" ? (value == "0" || value == "1") && macky::WriteRememberedFullscreen(State(), value == "1")
                  : key == "share" ? (value == "0" || value == "1") && macky::shared_cache::WriteConsent(State(), value == "1")
                  : key == "reports" ? (value == "0" || value == "1") && macky::reports::SetEnabled(State(), value == "1")
                  : key == "update_channel" ? (value == "stable" || value == "beta") && macky::update::WriteChannel(State(), macky::update::ChannelFromText(value))
                                      : (yes_or_no || key == "root") && macky::helper::SetValue(State(), key, value);
    return ok ? Settings() : (out.Failed("set", "write_error", key), 1);
}

// ---- Copies, as the launcher asks for them ----

uint64_t SizeOf(const std::string& folder) {
    macky::install::Tree tree;
    macky::install::ListTree(folder, &tree);
    return tree.bytes;
}
// Every copy has the files of every expansion: the store says which ones the player has. Its last answer is kept, for when
// it is closed. Without any answer they are unknown, which is not the same as not having them.
constexpr macky::steam_bridge::AppId_t kExpansions[] = {2991170, 2991180, 4197940, 2991190, 3398380};
void AddExpansions(steps::Object& o) {
    if (SteamIsOpen())
        if (const auto owned = macky::steam_bridge::OwnedApps({std::begin(kExpansions), std::end(kExpansions)})) {
            std::string all = "none";
            for (const auto id : *owned) all += "," + std::to_string(id);
            if (all != macky::helper::Value(State(), "expansions")) macky::helper::SetValue(State(), "expansions", all);
        }
    const std::string known = macky::helper::Value(State(), "expansions");
    std::vector<std::string> packs;
    for (const auto id : kExpansions)
        if (known.find("," + std::to_string(id)) != std::string::npos) packs.push_back(std::to_string(id));
    o.List("packs", packs).Flag("packs_unknown", known.empty());
}
// It is played from where it is, so every copy is "in place": nothing is copied, and nothing there is ours to delete.
void SendCopy(const copies::Report& c, bool from_steam) {
    const std::string state = c.state == copies::State::Ok ? "ok" : c.state == copies::State::Missing ? "not_the_game" : std::string(copies::StateName(c.state)).substr(5);
    steps::Object o;
    o.Text("result", "copy").Text("state", state);
    if (c.state != copies::State::Missing)
        o.Flag("in_place", true).Text("source", from_steam ? "steam" : "pc").Text("root", c.root).Text("exe", c.root + "/AoMRT_s.exe").Number("bytes", static_cast<int64_t>(SizeOf(c.root)));
    if (c.state != copies::State::Missing) AddExpansions(o);
    out.Line(o);
}
int Scan() {
    out.Running("scan");
    const copies::Report steam = copies::FindInSteam(CopyRules());
    if (steam.state != copies::State::Missing) SendCopy(steam, true);
    std::error_code ec;
    out.Line(steps::Object().Text("result", "steam").Flag("has_library", fs::exists(macky::sources::DefaultSteamRoot(), ec))
                 .Flag("downloaded", steam.state != copies::State::Missing && steam.state != copies::State::Updating));
    return out.Done("scan"), 0;
}
int Check(const std::string& folder) {
    const copies::Report c = CopyIn(folder);
    return SendCopy(c, c.root.find("/steamapps/common/") != std::string::npos), 0;
}
int Report(const std::string& log, const std::string& zip) {
    macky::diag::Options o;
    o.app_name = "AoMRetold";
    o.exe_path = Copy().state == copies::State::Missing ? "" : Exe();
    o.shader_cache_dir = ShaderCache();
    o.log_path = log;
    o.extra_info.push_back({"copy", copies::StateName(Copy().state)});
    return macky::helper::Report(out, o, zip);
}
macky::reports::Options FailureReports() {
    macky::reports::Options o;
    o.game_id = "aomretold-mac";
    // The helper is not the app's main program, so its own bundle has no version.
    NSDictionary* info = [NSDictionary dictionaryWithContentsOfFile:[NSString stringWithUTF8String:(App() + "/Info.plist").c_str()]];
    if (NSString* version = info[@"CFBundleShortVersionString"]) o.app_version = version.UTF8String;
    o.exe_path = Copy().state == copies::State::Missing ? "" : Exe();
    o.state_dir = State();
    o.endpoint_url = Env("MACKY_AOM_REPORTS_URL").empty() ? kSharedCache : Env("MACKY_AOM_REPORTS_URL");  // tests: a local Worker
    return o;
}

// ---- Fonts ----

void SendFile(const char* kind, const std::string& name, const std::vector<uint8_t>& bytes) {
    out.Line(steps::Object().Text("result", kind).Text("name", name).Text("data", [[NSData dataWithBytes:bytes.data() length:bytes.size()] base64EncodedStringWithOptions:0].UTF8String));
}

// What the launcher takes from the game's own interface: its fonts. The logo is in resources/.
void SendFonts(const std::string& ui) {
    constexpr std::pair<const char*, const char*> kFonts[] = {{"heading", "Fonts/constanb.ttf"}, {"text", "Fonts/segoeui.ttf"}};
    macky::formats::Bar resources;
    std::vector<uint8_t> bytes;
    const auto read = [&bytes](macky::formats::Bar& bar, const std::string& name) {
        const int i = bar.Find(name);
        return i >= 0 && bar.Read(bar.Entries()[static_cast<size_t>(i)], bytes);
    };
    if (resources.Open(ui + "UIResources.bar"))
        for (const auto& [name, file] : kFonts)
            if (read(resources, file)) SendFile("font", name, bytes);
}

// The fonts. Nothing is kept on disk.
int Art(const std::string& root) {
    if (!root.empty()) SendFonts(root + "/game/ui/");
    return out.Done("art"), 0;
}

} // namespace

int main(int argc, char** argv) {
    @autoreleasepool {
        steps::InstallStopSignals();
        const std::vector<std::string> a(argv + 1, argv + argc);
        const std::string cmd = a.empty() ? "" : a[0];
        if (cmd == "steps") return out.Line(Steps().Describe()), 0;
        if (cmd == "prepare") return static_cast<int>(Steps().Run(out));
        if (cmd == "install_tools") return macky::helper::InstallTools(out);
        if (cmd == "play") return Play();
        if (cmd == "settings") return Settings();
        if (cmd == "set" && a.size() == 3) return Set(a[1], a[2]);
        if (cmd == "scan") return Scan();
        if (cmd == "check" && a.size() == 2) return Check(a[1]);
        if (cmd == "report" && a.size() == 3) return Report(a[1], a[2]);
        if (cmd == "failure" || cmd == "send_reports") return macky::reports::Command(out, FailureReports(), a);
        if (cmd == "texts" && a.size() == 2)
            return macky::helper::Texts(out, {{a[1] + "/macky", a[1]}, {"macky.launcher.", "aom.launcher."}, Language().code, kLanguages});
        if (cmd == "art") return Art(a.size() > 1 ? a[1] : Copy().root);
        if (cmd == "update_check") return macky::update::CheckCommand(out, macky::update::OptionsOf(fs::path(App()).parent_path().string(), State() + "/update"));
        if (cmd == "update") return macky::update::InstallCommand(out, macky::update::OptionsOf(fs::path(App()).parent_path().string(), State() + "/update"));
        std::fprintf(stderr, "usage: aom_launcher_helper scan | check <folder> | steps | prepare | install_tools | play | settings | set <key> <value> | texts <folder> | art [folder] | report <log> <zip> | failure <crash|step> <where> <code> [<log> [<detail>]] | send_reports | update_check | update\n");
        return 64;
    }
}
