cmake_minimum_required(VERSION 3.24)
project(ktx_external LANGUAGES C CXX)
include(ExternalProject)
include(ProcessorCount)

if((NOT WIN32 AND NOT CMAKE_SYSTEM_NAME STREQUAL "Linux") OR CMAKE_CONFIGURATION_TYPES)
    message(FATAL_ERROR "Use Windows or Linux with a single-configuration generator (Ninja) and separate Debug/Release directories")
endif()
if(NOT CMAKE_BUILD_TYPE)
    set(CMAKE_BUILD_TYPE Release CACHE STRING "ktx configuration" FORCE)
endif()
if(NOT CMAKE_BUILD_TYPE MATCHES "^(Debug|Release|RelWithDebInfo|MinSizeRel)$")
    message(FATAL_ERROR "Unsupported CMAKE_BUILD_TYPE: ${CMAKE_BUILD_TYPE}")
endif()

option(__REACTOS__ "Target Windows XP/ReactOS" OFF)
if(__REACTOS__)
    if(NOT MINGW OR NOT CMAKE_SIZEOF_VOID_P EQUAL 4)
        message(FATAL_ERROR "XP requires 32-bit MinGW targeting MSVCRT, without UCRT")
    endif()
    include(CheckCSourceCompiles)
    check_c_source_compiles("#include <_mingw.h>\n#ifdef _UCRT\n#error UCRT is unavailable on XP\n#endif\nint main(void) { return 0; }" KTX_XP_MSVCRT_TOOLCHAIN)
    if(NOT KTX_XP_MSVCRT_TOOLCHAIN)
        message(FATAL_ERROR "The XP toolchain must use MSVCRT, not UCRT")
    endif()
    set(profile xp)
elseif(CMAKE_SYSTEM_NAME STREQUAL "Linux")
    set(profile linux)
else()
    if(NOT MSVC AND NOT MINGW)
        message(FATAL_ERROR "Supported Windows compilers: MSVC and MinGW")
    endif()
    set(profile windows)
endif()

find_program(KTX_BASH_EXECUTABLE NAMES bash bash.exe
    HINTS "$ENV{ProgramFiles}/Git/bin" "C:/Program Files/Git/bin")
if(NOT KTX_BASH_EXECUTABLE)
    message(FATAL_ERROR "MISSING_DEPENDENCY:bash: install Git for Windows (Bash) before building KTX")
endif()

set(KTX_VERSION "4.4.2" CACHE STRING "Pinned ktx release")
set(KTX_SHA256 "" CACHE STRING "SHA256 for a custom release")
set(KTX_URL "" CACHE STRING "Optional archive URL or local file")
set(KTX_SOURCE_DIR "" CACHE PATH "Optional existing unmodified sources")

ProcessorCount(default_jobs)
if(NOT default_jobs)
    set(default_jobs 4)
endif()
if(DEFINED ENV{CMAKE_BUILD_PARALLEL_LEVEL} AND NOT "$ENV{CMAKE_BUILD_PARALLEL_LEVEL}" STREQUAL "")
    set(default_jobs "$ENV{CMAKE_BUILD_PARALLEL_LEVEL}")
endif()
set(KTX_JOBS "${default_jobs}" CACHE STRING "Parallel build jobs")
if(NOT KTX_JOBS MATCHES "^[1-9][0-9]*$")
    message(FATAL_ERROR "KTX_JOBS must be positive")
endif()

set(hash_4.4.2 9412cb45045a503005acd47d98f9e8b47154634a50b4df21e17a1dfa8971d323)
if(KTX_SHA256)
    set(archive_hash "${KTX_SHA256}")
else()
    set(archive_hash "${hash_${KTX_VERSION}}")
endif()
if(NOT archive_hash AND NOT KTX_SOURCE_DIR)
    message(FATAL_ERROR "Supply KTX_SHA256 for unlisted releases")
endif()

if(CMAKE_CXX_COMPILER_ARCHITECTURE_ID STREQUAL "ARM64" OR CMAKE_SYSTEM_PROCESSOR MATCHES "^(arm64|aarch64)$")
    set(target_arch arm64)
elseif(CMAKE_SIZEOF_VOID_P EQUAL 8)
    set(target_arch x64)
else()
    set(target_arch Win32)
endif()

if(WIN32)
    if(MSVC)
        set(toolchain_name msvc)
    else()
        set(toolchain_name mingw)
    endif()
else()
    string(TOLOWER "${CMAKE_CXX_COMPILER_ID}" toolchain_name)
    if(NOT toolchain_name)
        set(toolchain_name linux)
    endif()
endif()

get_filename_component(default_external_root
    "${CMAKE_CURRENT_SOURCE_DIR}/../../../../operating_system/external_build" ABSOLUTE)
set(EXTERNAL_BUILD_ROOT "${default_external_root}" CACHE PATH "Shared external_build root")
get_filename_component(EXTERNAL_BUILD_ROOT "${EXTERNAL_BUILD_ROOT}" ABSOLUTE)

set(KTX_INSTALL_DIR
    "${EXTERNAL_BUILD_ROOT}/_prefix/graphics3d/ktx/${toolchain_name}/${target_arch}/${CMAKE_BUILD_TYPE}"
    CACHE PATH "Installed ktx SDK")
get_filename_component(KTX_INSTALL_DIR "${KTX_INSTALL_DIR}" ABSOLUTE)

set(build_root "${EXTERNAL_BUILD_ROOT}/.build/ktx/${toolchain_name}/${target_arch}/${CMAKE_BUILD_TYPE}/formula")
if(DEFINED EXTERNAL_BUILD_HEADER_STORAGE_ROOT)
    set(storage_root "${EXTERNAL_BUILD_HEADER_STORAGE_ROOT}")
elseif(WIN32)
    get_filename_component(storage_root
        "${CMAKE_CURRENT_SOURCE_DIR}/../../../../operating_system/storage-windows" ABSOLUTE)
else()
    get_filename_component(storage_root
        "${CMAKE_CURRENT_SOURCE_DIR}/../../../../operating_system/storage-linux" ABSOLUTE)
endif()

set(settings "${CMAKE_CURRENT_BINARY_DIR}/ktx-settings.cmake")
set(settings_content "# Generated ktx settings\n")
foreach(name IN ITEMS CMAKE_C_COMPILER CMAKE_CXX_COMPILER CMAKE_RC_COMPILER CMAKE_MAKE_PROGRAM
        CMAKE_SIZEOF_VOID_P CMAKE_CXX_COMPILER_ARCHITECTURE_ID CMAKE_BUILD_TYPE
        WIN32 MSVC MINGW __REACTOS__ KTX_VERSION KTX_INSTALL_DIR KTX_JOBS KTX_BASH_EXECUTABLE
        BUILD_BINARY_OUTPUT)
    string(APPEND settings_content "set(${name} [==[${${name}}]==])\n")
endforeach()
file(CONFIGURE OUTPUT "${settings}" CONTENT "${settings_content}" @ONLY)

if(KTX_SOURCE_DIR)
    if(NOT EXISTS "${KTX_SOURCE_DIR}/CMakeLists.txt" OR NOT EXISTS "${KTX_SOURCE_DIR}/include/ktx.h")
        message(FATAL_ERROR "KTX_SOURCE_DIR must contain ktx sources")
    endif()
    set(source_arguments SOURCE_DIR "${KTX_SOURCE_DIR}" DOWNLOAD_COMMAND "")
else()
    if(KTX_URL)
        set(download_url "${KTX_URL}")
    else()
        set(download_url "https://github.com/KhronosGroup/KTX-Software/archive/refs/tags/v${KTX_VERSION}.tar.gz")
    endif()
    set(source_arguments
        SOURCE_DIR "${EXTERNAL_BUILD_ROOT}/ktx"
        DOWNLOAD_DIR "${EXTERNAL_BUILD_ROOT}/.downloads/ktx"
        DOWNLOAD_COMMAND "${CMAKE_COMMAND}"
            "-DSOURCE_DIR=<SOURCE_DIR>"
            "-DARCHIVE_FILE=${EXTERNAL_BUILD_ROOT}/.downloads/ktx/ktx-${KTX_VERSION}.tar.gz"
            "-DARCHIVE_URL=${download_url}" "-DARCHIVE_SHA256=${archive_hash}"
            -P "${CMAKE_CURRENT_SOURCE_DIR}/prepare-source.cmake")
endif()

file(MAKE_DIRECTORY "${KTX_INSTALL_DIR}/include")
add_library(ktx SHARED IMPORTED GLOBAL)
if(WIN32)
    if(MSVC)
        set(implib "${KTX_INSTALL_DIR}/lib/ktx.lib")
    else()
        set(implib "${KTX_INSTALL_DIR}/lib/libktx.dll.a")
    endif()
    set(dll "${KTX_INSTALL_DIR}/bin/ktx.dll")
    set_target_properties(ktx PROPERTIES
        IMPORTED_IMPLIB "${implib}"
        IMPORTED_LOCATION "${dll}"
        INTERFACE_INCLUDE_DIRECTORIES "${KTX_INSTALL_DIR}/include"
        IMPORTED_NO_SYSTEM TRUE)
    set(ktx_byproducts "${implib}" "${dll}")
else()
    set(lib_so "${KTX_INSTALL_DIR}/lib/libktx.so")
    set_target_properties(ktx PROPERTIES
        IMPORTED_LOCATION "${lib_so}"
        INTERFACE_INCLUDE_DIRECTORIES "${KTX_INSTALL_DIR}/include"
        IMPORTED_NO_SYSTEM TRUE)
    set(ktx_byproducts "${lib_so}")
endif()
add_library(ktx::ktx ALIAS ktx)
add_library(KTX::ktx ALIAS ktx)

ExternalProject_Add(ktx_build ${source_arguments}
    PREFIX "${build_root}"
    BINARY_DIR "${build_root}/build"
    CONFIGURE_COMMAND "${CMAKE_COMMAND}" "-DSETTINGS_FILE=${settings}"
        "-DSOURCE_DIR=<SOURCE_DIR>" "-DBINARY_DIR=<BINARY_DIR>" -DPHASE=configure
        -P "${CMAKE_CURRENT_SOURCE_DIR}/configure.cmake"
    BUILD_COMMAND "${CMAKE_COMMAND}" "-DSETTINGS_FILE=${settings}"
        "-DBINARY_DIR=<BINARY_DIR>" -DPHASE=build
        -P "${CMAKE_CURRENT_SOURCE_DIR}/configure.cmake"
    INSTALL_COMMAND "${CMAKE_COMMAND}" "-DSETTINGS_FILE=${settings}"
        "-DBINARY_DIR=<BINARY_DIR>" -DPHASE=install
        -P "${CMAKE_CURRENT_SOURCE_DIR}/configure.cmake"
    BUILD_BYPRODUCTS ${ktx_byproducts}
    LOG_DOWNLOAD ON LOG_CONFIGURE ON LOG_BUILD ON LOG_INSTALL ON LOG_OUTPUT_ON_FAILURE ON)

ExternalProject_Add_StepDependencies(ktx_build configure "${settings}"
    "${CMAKE_CURRENT_SOURCE_DIR}/configure.cmake")

if(WIN32)
    include("${CMAKE_CURRENT_SOURCE_DIR}/stage-headers.cmake")
    external_build_stage_headers(ktx_build "${KTX_INSTALL_DIR}")

    ExternalProject_Add_Step(ktx_build stage_outputs
        COMMAND "${CMAKE_COMMAND}"
            "-DSDK_DIR=${KTX_INSTALL_DIR}"
            "-DSTORAGE_PROFILE_DIR=${storage_root}/${target_arch}/${CMAKE_BUILD_TYPE}"
            "-DMSVC=${MSVC}"
            -P "${CMAKE_CURRENT_SOURCE_DIR}/stage-outputs.cmake"
        DEPENDEES install
        ALWAYS TRUE
        COMMENT "Staging ktx outputs into ${storage_root}/${target_arch}/${CMAKE_BUILD_TYPE}")
endif()

add_dependencies(ktx ktx_build)
message(STATUS "ktx ${KTX_VERSION}: ${profile}, ${target_arch}, ${CMAKE_BUILD_TYPE}, install=${KTX_INSTALL_DIR}")
