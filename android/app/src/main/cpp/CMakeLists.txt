cmake_minimum_required(VERSION 3.22.1)
project(ear_app_audio)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

# Include Oboe via FetchContent (use local tarball)
include(FetchContent)
FetchContent_Declare(oboe
    URL file://${CMAKE_CURRENT_SOURCE_DIR}/oboe-1.10.0.tar.gz
)
FetchContent_MakeAvailable(oboe)

# Create audio engine library
add_library(ear_audio_engine SHARED
    audio_engine.cpp
    native_audio_bridge.cpp
    drc_processor.cpp
    feedback_cancellation.cpp
    equalizer.cpp
    noise_suppressor.cpp
)

# Link against Oboe and Android libraries
target_link_libraries(ear_audio_engine
    oboe
    android
    log
)

# Include directories
target_include_directories(ear_audio_engine PRIVATE
    ${CMAKE_CURRENT_SOURCE_DIR}
)
