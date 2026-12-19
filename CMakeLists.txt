cmake_minimum_required(VERSION 3.21)
project(omasamba LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)
set(CMAKE_AUTORCC ON)
if(NOT CMAKE_BUILD_TYPE)
  set(CMAKE_BUILD_TYPE Release)
endif()

find_package(Qt6 REQUIRED COMPONENTS Core Gui Network Qml Quick QuickControls2 DBus Test)

# Everything but main.cpp, shared by the app and the tests, so each source
# compiles once and a new file in src/ needs no line here.
file(GLOB omasamba_sources CONFIGURE_DEPENDS src/*.cpp src/*.h)
list(REMOVE_ITEM omasamba_sources ${CMAKE_SOURCE_DIR}/src/main.cpp)
add_library(omasamba_core STATIC ${omasamba_sources})
target_include_directories(omasamba_core PUBLIC src)
target_link_libraries(omasamba_core PUBLIC
  Qt6::Core Qt6::Gui Qt6::Network Qt6::Qml Qt6::Quick Qt6::QuickControls2 Qt6::DBus)
target_compile_options(omasamba_core PUBLIC -Wall -Wextra)

add_executable(omasamba src/main.cpp src/resources.qrc)
target_link_libraries(omasamba PRIVATE omasamba_core)

# The tests load the real Main.qml, so they carry the resources too.
enable_testing()
add_executable(omasamba_tests tests/omasamba_tests.cpp src/resources.qrc)
target_link_libraries(omasamba_tests PRIVATE omasamba_core Qt6::Test)
add_test(NAME omasamba_tests COMMAND omasamba_tests)
set_tests_properties(omasamba_tests PROPERTIES ENVIRONMENT QT_QPA_PLATFORM=offscreen)

# `cmake --install build --prefix ~/.local` puts the app in the launcher
# before it is packaged; a package installs the same files under /usr.
include(GNUInstallDirs)
install(TARGETS omasamba RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR})
install(FILES share/omasamba.desktop DESTINATION ${CMAKE_INSTALL_DATADIR}/applications)
install(FILES share/omasamba.svg DESTINATION ${CMAKE_INSTALL_DATADIR}/icons/hicolor/scalable/apps)
install(FILES LICENSE DESTINATION ${CMAKE_INSTALL_DATADIR}/licenses/omasamba)

find_package(Python3 REQUIRED COMPONENTS Interpreter)
add_test(NAME admin COMMAND ${Python3_EXECUTABLE} -B ${CMAKE_SOURCE_DIR}/tests/test_admin.py -v)

install(FILES helper/session.py DESTINATION share/omasamba)
install(CODE "set(omasamba_share \"${CMAKE_CURRENT_SOURCE_DIR}/share\")")
install(CODE [[
  foreach(name IN ITEMS omasamba-mounts omasamba-alerts)
    configure_file("${omasamba_share}/${name}.service.in"
                   "${CMAKE_CURRENT_LIST_DIR}/${name}.service" @ONLY)
    file(INSTALL "${CMAKE_CURRENT_LIST_DIR}/${name}.service"
         DESTINATION "${CMAKE_INSTALL_PREFIX}/share/systemd/user")
  endforeach()
]])
add_test(NAME local_operations COMMAND ${Python3_EXECUTABLE} -B ${CMAKE_SOURCE_DIR}/tests/test_local.py -v)
