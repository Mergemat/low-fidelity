# MUD 0.0.4 loads MUD_JUCE_DIR as a subdirectory before declaring its
# native targets. Use the same JUCE tree and add our CanvasProgram only
# to Pitch Please's host translation unit, never to the DSP or JUCE.
if(DEFINED ENV{PITCH_PLEASE_JUCE_DIR} AND NOT "$ENV{PITCH_PLEASE_JUCE_DIR}" STREQUAL "")
    set(juce "$ENV{PITCH_PLEASE_JUCE_DIR}")
elseif(DEFINED ENV{MUD_TOOLS_DIR})
    set(juce "$ENV{MUD_TOOLS_DIR}/JUCE")
else()
    set(juce "${CMAKE_SOURCE_DIR}/../sdk/JUCE")
endif()
get_filename_component(juce "${juce}" ABSOLUTE)
add_subdirectory("${juce}" sdk)

set(ink "${CMAKE_CURRENT_SOURCE_DIR}/Ink.hpp")
if(MSVC)
    set(include_ink "/FI\"${ink}\"")
else()
    set(include_ink "-include \"${ink}\"")
endif()
set_property(SOURCE "${CMAKE_SOURCE_DIR}/MUDHost.cpp" DIRECTORY "${CMAKE_SOURCE_DIR}"
             APPEND_STRING PROPERTY COMPILE_FLAGS " ${include_ink}")
set_property(SOURCE "${CMAKE_SOURCE_DIR}/MUDHost.cpp" DIRECTORY "${CMAKE_SOURCE_DIR}"
             APPEND PROPERTY COMPILE_DEFINITIONS MUD_CANVAS=1)
