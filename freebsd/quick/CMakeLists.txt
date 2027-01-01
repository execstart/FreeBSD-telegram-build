# A small program that takes Telegram's place in the quick test. It is built like Telegram is:
# with FreeBSD's Qt, Qt's code generator, a precompiled header and the API ID.
cmake_minimum_required(VERSION 3.25)
project(quick LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 20)
set(CMAKE_AUTOMOC ON)
find_package(Qt6 REQUIRED COMPONENTS Core Gui Widgets Network Svg)
add_executable(Telegram main.cpp)
target_precompile_headers(Telegram PRIVATE <QtWidgets/QWidget>)
target_compile_definitions(Telegram PRIVATE TDESKTOP_API_ID=${TDESKTOP_API_ID} TDESKTOP_API_HASH=${TDESKTOP_API_HASH})
target_link_libraries(Telegram PRIVATE Qt6::Widgets Qt6::Network Qt6::Svg tdesktop_rust)
