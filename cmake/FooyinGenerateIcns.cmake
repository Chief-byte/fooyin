cmake_minimum_required(VERSION 3.16)

if(NOT DEFINED ICONSET_DIR OR NOT DEFINED OUTPUT_ICNS OR NOT DEFINED SOURCE_DIR)
    message(FATAL_ERROR "ICONSET_DIR, OUTPUT_ICNS, and SOURCE_DIR must be set")
endif()

file(REMOVE_RECURSE "${ICONSET_DIR}")
file(MAKE_DIRECTORY "${ICONSET_DIR}")

function(resize_icon source_name dest_name size)
    execute_process(
        COMMAND sips -z "${size}" "${size}" "${SOURCE_DIR}/${source_name}" --out "${ICONSET_DIR}/${dest_name}"
        RESULT_VARIABLE resize_result
        OUTPUT_QUIET
        ERROR_QUIET
    )
    if(NOT resize_result EQUAL 0)
        message(FATAL_ERROR "Failed to generate ${dest_name}")
    endif()
endfunction()

# macOS Big Sur+ icon: 1024px master on the Apple icon grid (824px continuous
# rounded square). All iconset sizes are scaled down from it.
set(MASTER_ICON "macos/fooyin-1024.png")
resize_icon("${MASTER_ICON}" "icon_16x16.png" 16)
resize_icon("${MASTER_ICON}" "icon_16x16@2x.png" 32)
resize_icon("${MASTER_ICON}" "icon_32x32.png" 32)
resize_icon("${MASTER_ICON}" "icon_32x32@2x.png" 64)
resize_icon("${MASTER_ICON}" "icon_128x128.png" 128)
resize_icon("${MASTER_ICON}" "icon_128x128@2x.png" 256)
resize_icon("${MASTER_ICON}" "icon_256x256.png" 256)
resize_icon("${MASTER_ICON}" "icon_256x256@2x.png" 512)
resize_icon("${MASTER_ICON}" "icon_512x512.png" 512)
resize_icon("${MASTER_ICON}" "icon_512x512@2x.png" 1024)

execute_process(
    COMMAND iconutil -c icns "${ICONSET_DIR}" -o "${OUTPUT_ICNS}"
    RESULT_VARIABLE iconutil_result
    OUTPUT_QUIET
    ERROR_QUIET
)
if(NOT iconutil_result EQUAL 0)
    message(FATAL_ERROR "Failed to generate ${OUTPUT_ICNS}")
endif()
