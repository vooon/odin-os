# SPDX-License-Identifier: Apache-2.0
cmake_minimum_required(VERSION 3.16)
project(odin-agent LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_package(Threads REQUIRED)
# cpp-httplib is a single header in the sysroot.

add_executable(odin-agent main.cpp)
# -fPIC, not -fPIE: with -fPIE the vendor GCC 10.2 addresses the weak
# thread-local variables of cpp-httplib relative to the thread pointer, which
# its linker then refuses in a position-independent executable.
target_compile_options(odin-agent PRIVATE -Wall -Wextra -Os -fPIC)
target_link_libraries(odin-agent PRIVATE swupdate atomic Threads::Threads)
# GCC 10 on RISC-V needs libatomic for one-byte atomics.
# musl gives threads a 128 kB stack by default; the HTTP library wants more.
target_link_options(odin-agent PRIVATE -Wl,-z,stack-size=1048576)

install(TARGETS odin-agent RUNTIME DESTINATION sbin)
install(PROGRAMS odin-core-status DESTINATION bin)
