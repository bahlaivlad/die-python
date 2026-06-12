# Post-fetch fixups for die_library sources, run as FetchContent PATCH_COMMAND
# from the die_library source directory. Must stay idempotent: the command can
# run again on re-population.

# XArchive's xdeflatedecoder.cpp defines the zlib-style `local` macro
# (`#define local static`) and later includes Qt headers that, on macOS, pull
# in CoreFoundation's CFMessagePort.h which uses `local` as a parameter name.
# Undefine the macro before those includes; nothing below them uses it.
set(XDEFLATE "dep/XArchive/Algos/xdeflatedecoder.cpp")
if(EXISTS "${XDEFLATE}")
  file(READ "${XDEFLATE}" CONTENT)
  if(NOT CONTENT MATCHES "#undef local")
    string(REPLACE
      "#include \"xdeflatedecoder.h\""
      "#undef local\n#include \"xdeflatedecoder.h\""
      CONTENT "${CONTENT}")
    file(WRITE "${XDEFLATE}" "${CONTENT}")
    message(STATUS "Patched ${XDEFLATE}: #undef local before includes")
  endif()
endif()
