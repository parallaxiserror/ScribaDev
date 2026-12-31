# Experimental port. The default build remains the executable reference for
# differential tests. The CLI uses locked Blood packages for TOML, XML and ZIP.
option(SCRIBA_BLOOD "Compile the Blood implementation of the desktop core" OFF)
if(NOT SCRIBA_BLOOD)
    return()
endif()
find_program(BLOOD_EXECUTABLE blood REQUIRED)
execute_process(COMMAND "${BLOOD_EXECUTABLE}" --version OUTPUT_VARIABLE blood_version
    COMMAND_ERROR_IS_FATAL ANY)
if(NOT blood_version MATCHES "^blood 0[.]0[.]28 ")
    message(FATAL_ERROR "Use Blood 0.0.28, found ${blood_version}")
endif()
set(blood_src "${CMAKE_CURRENT_LIST_DIR}/../blood")
file(GLOB blood_sources CONFIGURE_DEPENDS "${blood_src}/*.blood")
set(blood_dir "${CMAKE_CURRENT_BINARY_DIR}/blood")
file(MAKE_DIRECTORY "${blood_dir}")
set(blood_header "${blood_dir}/scriba_blood.h")
if(WIN32)
    set(blood_kind cdylib)
    set(blood_lib "${blood_dir}/scriba_blood.lib")
    set(blood_output "${blood_dir}/scriba_blood.dll")
    set(blood_products "${blood_lib}" "${blood_output}")
else()
    set(blood_kind staticlib)
    set(blood_lib "${blood_dir}/libscriba_blood.a")
    set(blood_output "${blood_lib}")
    set(blood_products "${blood_lib}")
endif()
add_custom_command(OUTPUT ${blood_products} "${blood_header}"
    COMMAND "${CMAKE_COMMAND}" -E env BLOOD_CPU=generic "${BLOOD_EXECUTABLE}"
        build scriba --offline --release --emit ${blood_kind}
        --emit-header "${blood_header}.tmp" -o "${blood_output}"
    COMMAND "${CMAKE_COMMAND}" -E copy_if_different "${blood_header}.tmp" "${blood_header}"
    DEPENDS ${blood_sources} "${BLOOD_EXECUTABLE}"
    WORKING_DIRECTORY "${blood_src}" VERBATIM)
add_custom_target(blood-build DEPENDS ${blood_products} "${blood_header}")
add_library(scriba-blood INTERFACE)
add_dependencies(scriba-blood blood-build)
target_compile_definitions(scriba-blood INTERFACE SCRIBA_BLOOD=1)
target_include_directories(scriba-blood INTERFACE "${blood_dir}")
target_link_libraries(scriba-blood INTERFACE "${blood_lib}")
if(WIN32)
    add_custom_target(stage-blood
        COMMAND "${CMAKE_COMMAND}" -E make_directory "$<TARGET_FILE_DIR:scriba_desktop>"
        COMMAND "${CMAKE_COMMAND}" -E copy_if_different "${blood_output}" "$<TARGET_FILE_DIR:scriba_desktop>/"
        VERBATIM)
    add_dependencies(stage-blood blood-build)
    add_dependencies(scriba-blood stage-blood)
endif()
if(WIN32 AND TARGET check-diarization)
    add_custom_command(TARGET stage-blood POST_BUILD
        COMMAND "${CMAKE_COMMAND}" -E make_directory "$<TARGET_FILE_DIR:check-diarization>"
        COMMAND "${CMAKE_COMMAND}" -E copy_if_different "${blood_output}" "$<TARGET_FILE_DIR:check-diarization>/" VERBATIM)
endif()
set(wave_cli "${blood_dir}/scriba-wav${CMAKE_EXECUTABLE_SUFFIX}")
add_custom_command(OUTPUT "${wave_cli}"
    COMMAND "${CMAKE_COMMAND}" -E env BLOOD_CPU=generic "${BLOOD_EXECUTABLE}"
        build scriba.main --offline --release --opt z -o "${wave_cli}"
    DEPENDS ${blood_sources} "${BLOOD_EXECUTABLE}" "${blood_header}"
    WORKING_DIRECTORY "${blood_src}" VERBATIM)
add_custom_target(scriba-wav ALL
    COMMAND "${CMAKE_COMMAND}" -E make_directory "$<TARGET_FILE_DIR:scriba_desktop>"
    COMMAND "${CMAKE_COMMAND}" -E copy_if_different "${wave_cli}" "$<TARGET_FILE_DIR:scriba_desktop>/"
    DEPENDS "${wave_cli}" VERBATIM)
target_link_libraries(scriba-speech PUBLIC scriba-blood)
if(TARGET scriba-diarization)
    target_link_libraries(scriba-diarization PUBLIC scriba-blood)
endif()
# Compile the Qt shell for size. Keep the ASR engines and codecs optimized
# for throughput. The two settings can be measured independently.
option(SCRIBA_COMPACT_UI "Optimize UI code for size in the Blood build" ON)
if(SCRIBA_COMPACT_UI)
    foreach(t scriba_desktop)
        if(MSVC)
            target_compile_options(${t} PRIVATE "$<$<AND:$<CONFIG:Release>,$<COMPILE_LANGUAGE:CXX>>:/O1>")
        else()
            target_compile_options(${t} PRIVATE "$<$<AND:$<CONFIG:Release>,$<COMPILE_LANGUAGE:CXX>>:-Os>")
        endif()
    endforeach()
endif()

function(scriba_windows_gui)
    set(gui "${blood_dir}/gui")
    file(MAKE_DIRECTORY "${gui}")
    configure_file("${blood_src}/windows/package.blood.in" "${gui}/package.blood" @ONLY)
    configure_file("${blood_src}/windows/main.blood.in" "${gui}/main.blood" COPYONLY)
    configure_file("${CMAKE_CURRENT_SOURCE_DIR}/../scriba/assets/scriba.ico" "${gui}/scriba.ico" COPYONLY)
    add_custom_command(OUTPUT "${gui}/ScribaDevApp.exe"
        COMMAND "${CMAKE_COMMAND}" -E env BLOOD_CPU=generic "${BLOOD_EXECUTABLE}"
            build scriba_gui.main --offline --release --opt z -o "${gui}/ScribaDevApp.exe"
        WORKING_DIRECTORY "${gui}"
        DEPENDS "${gui}/main.blood" "${gui}/package.blood" "${gui}/scriba.ico" "${BLOOD_EXECUTABLE}"
        VERBATIM)
    add_custom_target(ScribaDevApp ALL
        COMMAND "${CMAKE_COMMAND}" -E copy_if_different "${gui}/ScribaDevApp.exe" "${resources}/"
        DEPENDS "${gui}/ScribaDevApp.exe" VERBATIM)
    if(BUILD_TESTING)
        add_test(NAME blood-gui-path COMMAND "${BLOOD_EXECUTABLE}" test --offline)
        set_tests_properties(blood-gui-path PROPERTIES WORKING_DIRECTORY "${gui}")
    endif()
endfunction()

function(scriba_link_blood)
    foreach(t check-core check-capture check-qt check-records)
        if(TARGET ${t})
            target_link_libraries(${t} PRIVATE scriba-blood)
        endif()
    endforeach()
endfunction()
cmake_language(DEFER CALL scriba_link_blood)
if(BUILD_TESTING)
    add_executable(check-blood blood_check.cpp)
    target_include_directories(check-blood PRIVATE "${blood_dir}")
    target_link_libraries(check-blood PRIVATE "${blood_lib}")
    add_dependencies(check-blood blood-build)
    if(WIN32)
        add_dependencies(check-blood stage-blood)
    endif()
    add_test(NAME blood-differential COMMAND check-blood)
    add_test(NAME blood-wave-recovery COMMAND "${CMAKE_COMMAND}"
        "-Dwave=${wave_cli}" "-Ddir=${blood_dir}" -P "${CMAKE_CURRENT_SOURCE_DIR}/blood_wave_test.cmake")
    add_test(NAME blood-unit COMMAND "${BLOOD_EXECUTABLE}" test --offline)
    set_tests_properties(blood-unit PROPERTIES WORKING_DIRECTORY "${blood_src}")
endif()
