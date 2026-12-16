function(fooyin_macos_icu_soname library_path out_var)
    set(_soname "")
    execute_process(
        COMMAND /usr/bin/otool -D "${library_path}"
        OUTPUT_VARIABLE _otool_output
        OUTPUT_STRIP_TRAILING_WHITESPACE
        RESULT_VARIABLE _otool_result
        ERROR_QUIET
    )
    if(_otool_result EQUAL 0)
        string(REPLACE "\r\n" "\n" _otool_output "${_otool_output}")
        string(REPLACE "\n" ";" _otool_lines "${_otool_output}")
        list(LENGTH _otool_lines _otool_line_count)
        if(_otool_line_count GREATER 1)
            list(GET _otool_lines 1 _install_name)
            get_filename_component(_soname "${_install_name}" NAME)
        endif()
    endif()
    if(_soname STREQUAL "")
        get_filename_component(_soname "${library_path}" NAME)
    endif()
    set(${out_var} "${_soname}" PARENT_SCOPE)
endfunction()

function(fooyin_prepare_macos_icu)
    if(NOT APPLE)
        return()
    endif()

    get_filename_component(_fooyin_icu_library_dir "${ICU_UC_LIBRARY_RELEASE}" DIRECTORY)
    fooyin_macos_icu_soname("${ICU_UC_LIBRARY_RELEASE}" _fooyin_icu_uc_name)
    fooyin_macos_icu_soname("${ICU_I18N_LIBRARY_RELEASE}" _fooyin_icu_i18n_name)
    string(REPLACE "libicuuc" "libicudata" _fooyin_icu_data_name "${_fooyin_icu_uc_name}")
    set(_fooyin_icu_data_library "${_fooyin_icu_library_dir}/${_fooyin_icu_data_name}")

    file(REAL_PATH "${ICU_UC_LIBRARY_RELEASE}" _fooyin_icu_uc_realpath)
    file(REAL_PATH "${ICU_I18N_LIBRARY_RELEASE}" _fooyin_icu_i18n_realpath)
    file(REAL_PATH "${_fooyin_icu_data_library}" _fooyin_icu_data_realpath)

    set(FOOYIN_ICU_INCLUDE_DIR "${ICU_INCLUDE_DIR}" PARENT_SCOPE)
    set(FOOYIN_ICU_UC_LIBRARY_NAME "${_fooyin_icu_uc_name}" PARENT_SCOPE)
    set(FOOYIN_ICU_I18N_LIBRARY_NAME "${_fooyin_icu_i18n_name}" PARENT_SCOPE)
    set(FOOYIN_ICU_DATA_LIBRARY_NAME "${_fooyin_icu_data_name}" PARENT_SCOPE)
    set(FOOYIN_ICU_UC_LIBRARY_REALPATH "${_fooyin_icu_uc_realpath}" PARENT_SCOPE)
    set(FOOYIN_ICU_I18N_LIBRARY_REALPATH "${_fooyin_icu_i18n_realpath}" PARENT_SCOPE)
    set(FOOYIN_ICU_DATA_LIBRARY_REALPATH "${_fooyin_icu_data_realpath}" PARENT_SCOPE)
endfunction()
