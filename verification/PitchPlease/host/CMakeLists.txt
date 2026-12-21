cmake_minimum_required(VERSION 3.22)
project(PitchBench LANGUAGES C CXX OBJC OBJCXX)
set(JUCE_MODULES_ONLY ON CACHE BOOL "" FORCE)
add_subdirectory("${JUCE_DIR}" juce EXCLUDE_FROM_ALL)
add_executable(pitch-bench main.cpp)
target_compile_features(pitch-bench PRIVATE cxx_std_17)
target_compile_definitions(pitch-bench PRIVATE JUCE_PLUGINHOST_VST3=1 JUCE_USE_CURL=0
    JUCE_WEB_BROWSER=0 JUCE_USE_FLAC=0 JUCE_USE_OGGVORBIS=0)
target_link_libraries(pitch-bench PRIVATE juce::juce_audio_processors_headless)
