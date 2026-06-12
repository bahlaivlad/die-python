include(FetchContent)

cmake_path(SET ROOT_DIR NORMALIZE "${CMAKE_CURRENT_LIST_DIR}/..")

# Only use Qt6

set(QT_BUILD_VERSION "6.7.3")

# TODO (calladoum) : here we oversimplify by assuming that compilation HOST and TARGET have same architecture

if(WIN32)
  if (${CMAKE_HOST_SYSTEM_PROCESSOR} STREQUAL "AMD64")
    # python -m aqt install-qt -O build windows desktop ${QT_BUILD_VERSION} win64_msvc2019_64
    set(QT_BUILD_COMPILER "msvc2019_64")
  elseif(${CMAKE_HOST_SYSTEM_PROCESSOR} STREQUAL "ARM64")
    # python -m aqt install-qt -O build windows desktop ${QT_BUILD_VERSION} win64_msvc2019_64
    # python -m aqt install-qt -O build windows desktop ${QT_BUILD_VERSION} win64_msvc2019_arm64
    set(QT_BUILD_COMPILER "msvc2019_arm64")
  else()
    message(FATAL_ERROR, "Unsupported processor ${CMAKE_HOST_SYSTEM_PROCESSOR}")
  endif()

elseif(LINUX)
  if (${CMAKE_HOST_SYSTEM_PROCESSOR} STREQUAL "x86_64")
    # python -m aqt install-qt -O build linux desktop ${QT_BUILD_VERSION} linux_gcc_64 (x64)
    set(QT_BUILD_COMPILER "gcc_64")
  endif()

  if (${CMAKE_HOST_SYSTEM_PROCESSOR} STREQUAL "aarch64")
    # python -m aqt install-qt -O build linux_arm desktop ${QT_BUILD_VERSION} linux_gcc_arm64 (arm64)
    set(QT_BUILD_COMPILER "gcc_arm64")
  endif()

elseif(APPLE)
  # python -m aqt install-qt -O build mac desktop ${QT_BUILD_VERSION} clang_64
  set(QT_BUILD_COMPILER "macos")
else()
  message(FATAL_ERROR, "Unsupported OS")
endif()

if(NOT QT_BUILD_COMPILER)
  message(FATAL_ERROR "Invalid Qt compiler setting")
else()
  message(STATUS "CMAKE_HOST_SYSTEM_PROCESSOR: ${CMAKE_HOST_SYSTEM_PROCESSOR}")
  message(STATUS "QT_BUILD_VERSION: ${QT_BUILD_VERSION}")
  message(STATUS "QT_BUILD_COMPILER: ${QT_BUILD_COMPILER}")
endif()

set(Qt6_CMAKE_ROOT "${ROOT_DIR}/build/${QT_BUILD_VERSION}/${QT_BUILD_COMPILER}/lib/cmake")
set(Qt6_DIR ${Qt6_CMAKE_ROOT}/Qt6)
set(QT_DIR ${Qt6_DIR})

if(WIN32 AND ${CMAKE_HOST_SYSTEM_PROCESSOR} STREQUAL "ARM64")
  # WoA only - set cross-compile path
  set(QT_HOST_PATH "${ROOT_DIR}/build/${QT_BUILD_VERSION}/msvc2019_64")
endif()

message(STATUS "Qt6_CMAKE_ROOT: ${Qt6_CMAKE_ROOT}")
message(STATUS "Qt6_DIR: ${Qt6_DIR}")

list(INSERT CMAKE_MODULE_PATH 0
  ${Qt6_CMAKE_ROOT}
  ${Qt6_DIR}
)

# Ensure the bundled Qt wins over any system-wide Qt (e.g. Homebrew) when Qt
# config files resolve their own dependencies (Qt6CoreTools, etc.)
list(INSERT CMAKE_PREFIX_PATH 0 "${ROOT_DIR}/build/${QT_BUILD_VERSION}/${QT_BUILD_COMPILER}")

find_package(Qt6 REQUIRED COMPONENTS Core Qml Concurrent)

file(STRINGS "${ROOT_DIR}/.dielib_commit" DIE_LIBRARY_GIT_TAG)
message(STATUS "Using tag ${DIE_LIBRARY_GIT_TAG} for DieLibrary")
FetchContent_Declare(
  DieLibrary
  GIT_REPOSITORY "https://github.com/horsicq/die_library"
  GIT_TAG "${DIE_LIBRARY_GIT_TAG}"
  PATCH_COMMAND ${CMAKE_COMMAND} -P "${CMAKE_CURRENT_LIST_DIR}/PatchDieLibrary.cmake"
)

set(DIE_BUILD_AS_STATIC ON CACHE INTERNAL "")
FetchContent_MakeAvailable( DieLibrary )

# The xsimd component of Formats unconditionally adds x86 SIMD flags
# (-msse/-mavx2) and the USE_SSE2 define under GCC/Clang, which breaks
# non-x86 targets. The runtime dispatcher in xsimd.c never enables SSE2/AVX2
# on non-x86 CPUs, so dropping them is safe (functions fall back to -1 /
# "not available").
# The zlib vendored by XArchive predates zlib 1.2.12: its zutil.h treats
# TARGET_OS_MAC (predefined by recent Apple clang) as Mac OS Classic and
# #defines fdopen to NULL, breaking the macOS SDK's stdio. Pre-defining
# fdopen as a self-referencing macro skips that branch (guarded by #ifndef).
if(APPLE)
  foreach(XARCHIVE_CONSUMER zlib die)
    if(TARGET ${XARCHIVE_CONSUMER})
      target_compile_definitions(${XARCHIVE_CONSUMER} PRIVATE "fdopen=fdopen")
    endif()
  endforeach()
  if(TARGET die)
    # XArchive's Algos sources still use the C++17-removed `register` keyword
    target_compile_options(die PRIVATE -Wno-register)
  endif()
endif()

if(NOT CMAKE_SYSTEM_PROCESSOR MATCHES "(x86_64|AMD64|i.86)")
  foreach(XSIMD_TARGET xsimd_sse2 xsimd_avx2)
    if(TARGET ${XSIMD_TARGET})
      get_target_property(XSIMD_OPTS ${XSIMD_TARGET} COMPILE_OPTIONS)
      if(XSIMD_OPTS)
        list(REMOVE_ITEM XSIMD_OPTS -msse -msse2 -mavx -mavx2)
        set_target_properties(${XSIMD_TARGET} PROPERTIES COMPILE_OPTIONS "${XSIMD_OPTS}")
      endif()
      get_target_property(XSIMD_DEFS ${XSIMD_TARGET} COMPILE_DEFINITIONS)
      if(XSIMD_DEFS)
        list(REMOVE_ITEM XSIMD_DEFS USE_SSE2)
        set_target_properties(${XSIMD_TARGET} PROPERTIES COMPILE_DEFINITIONS "${XSIMD_DEFS}")
      endif()
    endif()
  endforeach()
endif()

message(STATUS "Using DieLibrary in '${dielibrary_SOURCE_DIR}'")

list(APPEND CMAKE_MODULE_PATH "${dielibrary_SOURCE_DIR}/dep/build_tools/cmake")
