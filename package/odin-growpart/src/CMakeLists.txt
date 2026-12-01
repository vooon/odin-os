# SPDX-License-Identifier: Apache-2.0
cmake_minimum_required(VERSION 3.13)
project(odin-growpart C)

find_package(PkgConfig REQUIRED)
pkg_check_modules(FDISK REQUIRED IMPORTED_TARGET fdisk)

add_executable(odin-growpart growpart.c)
target_compile_options(odin-growpart PRIVATE -Wall -Wextra -Os)
target_link_libraries(odin-growpart PRIVATE PkgConfig::FDISK)

install(TARGETS odin-growpart RUNTIME DESTINATION sbin)
