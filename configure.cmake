include("${SETTINGS_FILE}")

if(PHASE STREQUAL "configure")
    file(MAKE_DIRECTORY "${BINARY_DIR}")
    set(override_file "${BINARY_DIR}/normalize-ktx.cmake")
    file(WRITE "${override_file}" [=[
# Keep upstream's generated version header out of the verified source tree.
function(create_version_header dest_path target)
    file(MAKE_DIRECTORY "${CMAKE_BINARY_DIR}/generated-version")
    file(CONFIGURE OUTPUT "${CMAKE_BINARY_DIR}/generated-version/version.h"
        CONTENT "#define LIBKTX_VERSION @KTX_GIT_VERSION_FULL@\n#define LIBKTX_DEFAULT_VERSION @KTX_GIT_VERSION_FULL@.__default__\n" @ONLY)
    target_include_directories(${target} PRIVATE "${CMAKE_BINARY_DIR}/generated-version")
endfunction()
function(_normalize_ktx)
    set_target_properties(ktx PROPERTIES
        OUTPUT_NAME ktx RUNTIME_OUTPUT_NAME ktx ARCHIVE_OUTPUT_NAME ktx
        PDB_NAME ktx PREFIX "" DEBUG_POSTFIX "" RELEASE_POSTFIX "" SUFFIX ".dll"
        PDB_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/symbols")
    # Merge the upstream export lists in the build tree, omitting DLL names.
    if(MINGW)
        set(abi_suffix _mingw)
    else()
        set(abi_suffix "")
    endif()
    set(exports "EXPORTS\n")
    foreach(component IN ITEMS internalexport internalexport_write)
        file(READ "${CMAKE_SOURCE_DIR}/lib/${component}${abi_suffix}.def" definitions)
        string(REGEX REPLACE "(^|\n)[ \t]*(LIBRARY|DESCRIPTION|EXPORTS)[^\n]*" "\\1" definitions "${definitions}")
        string(APPEND exports "${definitions}\n")
    endforeach()
    set(exports_file "${CMAKE_BINARY_DIR}/ktx-exports.def")
    if(EXISTS "${exports_file}")
        file(READ "${exports_file}" previous_exports)
    endif()
    if(NOT previous_exports STREQUAL exports)
        file(WRITE "${exports_file}" "${exports}")
    endif()
    get_target_property(sources ktx SOURCES)
    list(FILTER sources EXCLUDE REGEX "\\.def")
    set_property(TARGET ktx PROPERTY SOURCES "${sources}")
    target_sources(ktx PRIVATE "${CMAKE_BINARY_DIR}/ktx-exports.def")
endfunction()
if(WIN32)
    cmake_language(DEFER CALL _normalize_ktx)
endif()
]=])
    set(args -G Ninja
        "-DCMAKE_BUILD_TYPE=${CMAKE_BUILD_TYPE}"
        "-DCMAKE_INSTALL_PREFIX=${KTX_INSTALL_DIR}"
        -DCMAKE_INSTALL_LIBDIR=lib -DCMAKE_INSTALL_BINDIR=bin
        -DCMAKE_INSTALL_INCLUDEDIR=include
        "-DCMAKE_PROJECT_KTX-Software_INCLUDE=${override_file}"
        "-DKTX_GIT_VERSION_FULL=v${KTX_VERSION}"
        "-DBASH_EXECUTABLE=${KTX_BASH_EXECUTABLE}"
        -DBUILD_SHARED_LIBS=ON -DKTX_FEATURE_TESTS=OFF
        -DKTX_FEATURE_TOOLS=OFF -DKTX_FEATURE_TOOLS_CTS=OFF
        -DKTX_FEATURE_DOC=OFF -DKTX_FEATURE_JNI=OFF -DKTX_FEATURE_PY=OFF
        -DKTX_FEATURE_LOADTEST_APPS=OFF -DKTX_GENERATE_VK_FILES=OFF
        -DKTX_FEATURE_GL_UPLOAD=ON -DKTX_FEATURE_VK_UPLOAD=OFF
        -DBASISU_SUPPORT_OPENCL=OFF -DKTX_WERROR=OFF)
    foreach(name IN ITEMS CMAKE_C_COMPILER CMAKE_CXX_COMPILER CMAKE_RC_COMPILER CMAKE_MAKE_PROGRAM)
        if(${name})
            list(APPEND args "-D${name}=${${name}}")
        endif()
    endforeach()
    if(MSVC)
        list(APPEND args "-DCMAKE_C_FLAGS_DEBUG=/MDd /Zi /Ob0 /Od /RTC1"
            "-DCMAKE_CXX_FLAGS_DEBUG=/MDd /Zi /Ob0 /Od /RTC1"
            "-DCMAKE_SHARED_LINKER_FLAGS_DEBUG=/DEBUG"
            "-DCMAKE_C_FLAGS_RELEASE=/MD /O2 /Ob2 /DNDEBUG"
            "-DCMAKE_CXX_FLAGS_RELEASE=/MD /O2 /Ob2 /DNDEBUG")
    elseif(__REACTOS__)
        list(APPEND args -DBASISU_SUPPORT_SSE=OFF
            "-DCMAKE_C_FLAGS=-D_WIN32_WINNT=0x0501"
            "-DCMAKE_CXX_FLAGS=-D_WIN32_WINNT=0x0501"
            "-DCMAKE_SHARED_LINKER_FLAGS=-static-libgcc -static-libstdc++")
    elseif(NOT WIN32)
        list(APPEND args -DCMAKE_BUILD_WITH_INSTALL_RPATH=ON "-DCMAKE_INSTALL_RPATH=\$ORIGIN")
    endif()
    execute_process(COMMAND "${CMAKE_COMMAND}" -S "${SOURCE_DIR}" -B "${BINARY_DIR}" ${args}
        COMMAND_ERROR_IS_FATAL ANY)
elseif(PHASE STREQUAL "build")
    execute_process(COMMAND "${CMAKE_COMMAND}" --build "${BINARY_DIR}" --target ktx --parallel "${KTX_JOBS}"
        COMMAND_ERROR_IS_FATAL ANY)
elseif(PHASE STREQUAL "install")
    execute_process(COMMAND "${CMAKE_COMMAND}" --install "${BINARY_DIR}"
        COMMAND_ERROR_IS_FATAL ANY)
    if(MSVC AND CMAKE_BUILD_TYPE STREQUAL "Debug")
        file(COPY_FILE "${BINARY_DIR}/symbols/ktx.pdb" "${KTX_INSTALL_DIR}/bin/ktx.pdb")
    elseif(NOT WIN32 AND BUILD_BINARY_OUTPUT)
        file(GLOB ktx_so_files "${KTX_INSTALL_DIR}/lib/libktx.so*")
        if(ktx_so_files)
            file(MAKE_DIRECTORY "${BUILD_BINARY_OUTPUT}")
            file(COPY ${ktx_so_files} DESTINATION "${BUILD_BINARY_OUTPUT}")
        endif()
    endif()
else()
    message(FATAL_ERROR "Unknown PHASE: ${PHASE}")
endif()
