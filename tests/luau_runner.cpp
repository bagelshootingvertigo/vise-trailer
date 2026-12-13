// luau_runner.exe: runs one Luau test file offline, without the game.
//
//   luau_runner.exe <test.luau> [--package <package dir>] [<lib dir> ...]
//
// Gives the script the standard Luau libraries, print, and a require(name) that loads
// <lib dir>/<name>.luau (first match wins, each module once), like vise-luau's shared
// scripts/lib loader. require("@/name") loads <package dir>/scripts/lib/<name>.luau, like a
// VISE package. Also gives __load_script(path, env) so a test can run the game script itself
// against a fake `vise` table. Exit code 0 when the script ran to the end, 1 on any error.
//
// Both '/' and '\' separate path components, so the same test paths work on Windows and Linux.

#include "lua.h"
#include "lualib.h"
#include "luacode.h"

#include <cstdio>
#include <cstdlib>
#include <fstream>
#include <sstream>
#include <string>
#include <vector>

namespace {

std::vector<std::string> g_lib_dirs;
std::string g_package_dir;

// '/' works on both platforms; the tests write Windows-style paths.
std::string path_part(std::string p)
{
    for (char& c : p)
        if (c == '\\')
            c = '/';
    return p;
}

bool read_file(const std::string& path, std::string& out)
{
    std::ifstream f(path, std::ios::binary);
    if (!f)
        return false;
    std::ostringstream ss;
    ss << f.rdbuf();
    out = ss.str();
    return true;
}

// Compiles and loads `source` as a function on the stack. Returns false with the error on the stack.
bool load_chunk(lua_State* L, const std::string& source, const std::string& chunkname)
{
    size_t size = 0;
    char* bytecode = luau_compile(source.data(), source.size(), nullptr, &size);
    const int status = luau_load(L, ("=" + chunkname).c_str(), bytecode, size, 0);
    std::free(bytecode);
    return status == 0;
}

int lua_require(lua_State* L)
{
    const char* name = luaL_checkstring(L, 1);
    const std::string key = std::string("__module_") + name;
    lua_getfield(L, LUA_REGISTRYINDEX, key.c_str());
    if (!lua_isnil(L, -1))
        return 1;
    lua_pop(L, 1);

    std::string source;
    std::string path;
    if (std::string(name).rfind("@/", 0) == 0) {
        if (g_package_dir.empty())
            luaL_error(L, "require: no package dir for '%s' (pass --package)", name);
        path = path_part(g_package_dir) + "/scripts/lib/" + (name + 2) + ".luau";
        if (!read_file(path, source))
            path.clear();
    } else {
        for (const auto& dir : g_lib_dirs) {
            path = path_part(dir) + "/" + name + ".luau";
            if (read_file(path, source))
                break;
            path.clear();
        }
    }
    if (path.empty())
        luaL_error(L, "require: module '%s' not found", name);
    if (!load_chunk(L, source, name))
        lua_error(L);
    lua_call(L, 0, 1);
    if (lua_isnil(L, -1)) {
        lua_pop(L, 1);
        lua_pushboolean(L, 1);
    }
    lua_pushvalue(L, -1);
    lua_setfield(L, LUA_REGISTRYINDEX, key.c_str());
    return 1;
}

// __load_script(path, env): compiles the file and returns it as a function whose globals are
// `env` (a table; globals it does not set fall back to the runner's own globals).
int lua_load_script(lua_State* L)
{
    const char* path = luaL_checkstring(L, 1);
    luaL_checktype(L, 2, LUA_TTABLE);
    std::string source;
    if (!read_file(path_part(path), source))
        luaL_error(L, "__load_script: cannot read '%s'", path);
    if (!load_chunk(L, source, path))
        lua_error(L);
    lua_pushvalue(L, 2);
    lua_setfenv(L, -2);
    return 1;
}

} // namespace

int main(int argc, char** argv)
{
    if (argc < 2) {
        std::fprintf(stderr, "usage: luau_runner <test.luau> [--package <dir>] [lib dir ...]\n");
        return 2;
    }
    for (int i = 2; i < argc; ++i) {
        if (std::string(argv[i]) == "--package" && i + 1 < argc)
            g_package_dir = argv[++i];
        else
            g_lib_dirs.emplace_back(argv[i]);
    }

    lua_State* L = luaL_newstate();
    luaL_openlibs(L);
    lua_pushcfunction(L, lua_require, "require");
    lua_setglobal(L, "require");
    lua_pushcfunction(L, lua_load_script, "__load_script");
    lua_setglobal(L, "__load_script");

    std::string source;
    if (!read_file(path_part(argv[1]), source)) {
        std::fprintf(stderr, "cannot read %s\n", argv[1]);
        return 1;
    }
    int rc = 0;
    if (!load_chunk(L, source, argv[1]) || lua_pcall(L, 0, 0, 0) != 0) {
        std::fprintf(stderr, "FAILED: %s\n", lua_tostring(L, -1));
        rc = 1;
    }
    lua_close(L);
    return rc;
}
