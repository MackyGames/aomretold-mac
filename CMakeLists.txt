cmake_minimum_required(VERSION 3.20)
project(aomretold_mac LANGUAGES CXX OBJCXX)

# A tree without CMAKE_BUILD_TYPE builds unoptimized (several times slower): default to Release.
if(NOT CMAKE_BUILD_TYPE AND NOT CMAKE_CONFIGURATION_TYPES)
    set(CMAKE_BUILD_TYPE Release CACHE STRING "Build type" FORCE)
endif()
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)

set(MACKY_CORE_DIR "${CMAKE_CURRENT_SOURCE_DIR}/../macky-core" CACHE PATH "macky-core checkout")
add_subdirectory("${MACKY_CORE_DIR}" "${CMAKE_BINARY_DIR}/macky_core")

# The game's host is still macky-core's x64 one, with its `aom` case.
add_executable(AoMRetold "${MACKY_CORE_DIR}/tests/test_x64_hybrid.cpp")
target_link_libraries(AoMRetold PRIVATE macky_core)
target_compile_options(AoMRetold PRIVATE -UNDEBUG)

add_executable(aom_launcher_helper tools/launcher_helper.mm)
set_source_files_properties(tools/launcher_helper.mm PROPERTIES COMPILE_FLAGS "-fobjc-arc")
target_link_libraries(aom_launcher_helper PRIVATE macky_core "-framework CoreGraphics" "-framework Foundation" "-framework ImageIO")

find_program(MACKY_SWIFTC swiftc REQUIRED)
file(GLOB AOM_LAUNCHER_SOURCES CONFIGURE_DEPENDS "${MACKY_CORE_DIR}/launcher/*.swift" "${CMAKE_CURRENT_SOURCE_DIR}/launcher/*.swift")
add_custom_command(OUTPUT "${CMAKE_BINARY_DIR}/AoMLauncher"
    COMMAND ${MACKY_SWIFTC} -swift-version 6 -parse-as-library -O -target arm64-apple-macosx26.0 ${AOM_LAUNCHER_SOURCES} -o "${CMAKE_BINARY_DIR}/AoMLauncher"
    DEPENDS ${AOM_LAUNCHER_SOURCES}
    COMMENT "Compiling the launcher (Swift)"
    VERBATIM)

# `cmake --build build` leaves the whole app in build/. Nothing of the game is inside: it is prepared on the player's Mac.
set(AOM_DXC_LIB "${MACKY_CORE_DIR}/../.deps/DirectXShaderCompiler/build/lib/libdxcompiler.dylib" CACHE FILEPATH "libdxcompiler.dylib")
set(AOM_SIGN_IN "${CMAKE_CURRENT_SOURCE_DIR}/../xbox-bridge/.build/release/XboxSignIn" CACHE FILEPATH "XboxSignIn, from ../xbox-bridge")
set(AOM_ICON_EXE "" CACHE FILEPATH "AoMRT_s.exe of your copy, for the app's icon; the app then stays on this Mac")
add_custom_target(aom_app ALL
    COMMAND python3 "${CMAKE_CURRENT_SOURCE_DIR}/tools/bundle.py" --build "${CMAKE_BINARY_DIR}" --core "${MACKY_CORE_DIR}"
            --dxc "${AOM_DXC_LIB}" --sign-in "${AOM_SIGN_IN}" --icon-exe "${AOM_ICON_EXE}"
    DEPENDS AoMRetold aom_launcher_helper macky_recomp "${CMAKE_BINARY_DIR}/AoMLauncher"
    VERBATIM)
