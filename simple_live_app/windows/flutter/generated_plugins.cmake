#
# Generated file, do not edit.
#

list(APPEND FLUTTER_PLUGIN_LIST
  audio_service_win
  connectivity_plus
  dynamic_color
  firebase_core
  flutter_inappwebview_windows
  flutter_secure_storage_windows
  media_kit_libs_windows_video
  screen_retriever_windows
  url_launcher_windows
  share_plus
  volume_controller
  media_kit_video
  window_manager
)

list(APPEND FLUTTER_FFI_PLUGIN_LIST
  jni
  rust_lib_livecore
)

set(PLUGIN_BUNDLED_LIBRARIES)

foreach(plugin ${FLUTTER_PLUGIN_LIST})
  add_subdirectory(flutter/ephemeral/.plugin_symlinks/${plugin}/windows plugins/${plugin})
  target_link_libraries(${BINARY_NAME} PRIVATE ${plugin}_plugin)
  list(APPEND PLUGIN_BUNDLED_LIBRARIES $<TARGET_FILE:${plugin}_plugin>)
  list(APPEND PLUGIN_BUNDLED_LIBRARIES ${${plugin}_bundled_libraries})
endforeach(plugin)

foreach(ffi_plugin ${FLUTTER_FFI_PLUGIN_LIST})
  add_subdirectory(flutter/ephemeral/.plugin_symlinks/${ffi_plugin}/windows plugins/${ffi_plugin})
  list(APPEND PLUGIN_BUNDLED_LIBRARIES ${${ffi_plugin}_bundled_libraries})
endforeach(ffi_plugin)
