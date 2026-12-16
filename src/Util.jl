module Util

using Pkg
import Genie
using Compat

export project_path, @project_path, @wait

"""
    file_name_without_extension(file_name, extension = ".jl") :: String

Removes the file extension `extension` from `file_name`.
"""
function file_name_without_extension(file_name, extension = ".jl") :: String
  file_name[1:end-length(extension)]
end


"""
    function walk_dir(dir, paths = String[]; only_extensions = ["jl"], only_files = true, only_dirs = false) :: Vector{String}

Recursively walks dir and `produce`s non directories. If `only_files`, directories will be skipped. If `only_dirs`, files will be skipped.
"""
function walk_dir(dir, paths = String[];
                  only_extensions = ["jl"],
                  only_files = true,
                  only_dirs = false,
                  exceptions = Genie.config.watch_exceptions,
                  autoload_ignorefile = Genie.config.autoload_ignore_file,
                  test_function::Union{Function,Nothing} = nothing
                ) :: Vector{String}
  f = readdir(dir)

  for i in f
    full_path = joinpath(dir, i)

    for ex in exceptions
      if occursin(ex, full_path)
        continue
      end
    end

    if test_function !== nothing
      test_function(full_path) || continue
    end

    if isdir(full_path)
      isfile(joinpath(full_path, autoload_ignorefile)) && continue
      (! only_files || only_dirs) && push!(paths, full_path)
      Genie.Util.walk_dir(full_path, paths;
                          only_extensions = only_extensions,
                          only_files = only_files,
                          only_dirs = only_dirs,
                          exceptions = exceptions,
                          autoload_ignorefile = autoload_ignorefile,
                          test_function = test_function
                        )
    else
      only_dirs && continue

      ((last(split(i, ['.'])) in only_extensions) || isempty(only_extensions)) && push!(paths, full_path)
    end
  end

  paths
end
const walkdir = walk_dir


"""
    filterwhitespace(s::String, allowed::Vector{Char} = Char[]) :: String

Removes whitespaces from `s`, with the exception of the characters in `allowed`.
"""
function filterwhitespace(s::S, allowed::Vector{Char} = Char[])::String where {S<:AbstractString}
  filter(x -> (x in allowed) || ! isspace(x), string(s))
end


"""
    isprecompiling() :: Bool

Returns `true` if the current process is precompiling.
"""
isprecompiling() = ccall(:jl_generating_output, Cint, ()) == 1


const fws = filterwhitespace

"""
    dev_version(source::String) :: Union{String,Nothing}

Returns `"<branch>-<short-sha>"` for the git checkout at `source` (a `Pkg.develop`'d
package's path), using `Pkg`'s own bundled `LibGit2` rather than shelling out to an
external `git` binary. Returns `nothing` if `source` isn't a git repository, or on any
other git error (detached submodule, corrupted repo, etc.).
"""
function dev_version(source::String) :: Union{String,Nothing}
  try
    repo = Pkg.LibGit2.GitRepo(source)
    try
      branch = Pkg.LibGit2.shortname(Pkg.LibGit2.head(repo))
      sha = string(Pkg.LibGit2.head_oid(repo))[1:7]
      replace("$branch-$sha", r"[^0-9a-zA-Z_.-]+" => "_")
    finally
      close(repo)
    end
  catch
    nothing
  end
end

# The active project's dependencies, or none when its manifest is not
# resolved: an app built with PackageCompiler ships a Project.toml only.
function dependencies()
  try
    Pkg.dependencies()
  catch ex
    ex isa Pkg.Types.PkgError || rethrow()
    Dict{Base.UUID,Pkg.API.PackageInfo}()
  end
end

"""
    package_version(package::Union{Module,String}) :: String

Returns the version of a package, or "main" if the package is not installed.

If the package is `Pkg.develop`'d (tracking a local path rather than a registry
release), returns [`dev_version`](@ref)'s `"<branch>-<short-sha>"` instead of its
`Project.toml` version -- editing a dev'd package's source doesn't bump that version, so
using it here would silently keep stale asset URLs (see `Genie.Assets.assets_config`)
pointing at content that's since changed.

### Example

```julia

julia> package_version("Genie.jl")
"v0.23.0"
```
"""
function package_version(package::Union{Module,String}) :: String
  name = isa(package, Module) ? String(nameof(package)) : package
  endswith(name, ".jl") && (name = String(name[1:end-3]))

  pkg_dict = filter(x -> x.second.name == name, dependencies())
  if !isempty(pkg_dict)
    dep = first(pkg_dict)[2]
    if dep.is_tracking_path
      dv = dev_version(dep.source)
      dv !== nothing && return dv
    end
  end

  if isa(package, Module)
    version = pkgversion(package)
    version !== nothing && return "v$version"
  end

  isempty(pkg_dict) ? "main" : ("v" * string(first(pkg_dict)[2].version))
end

function expr_to_path(expr::Union{Expr, Symbol, String})::String
  path = String[]
  while expr isa Expr && expr.head == :call && expr.args[1] ∈ (:\, :/)
      push!(path, string(expr.args[3]))
      expr = expr.args[2]
  end
  push!(path, string(expr))
  return join(reverse(path), '/')
end

"""
    function project_path(path = dirname(Base.active_project()), error_if_not_found = true) :: String

Returns the path to the project directory of `path`. If no path is specified project_path returns the
project path of the active project.
If `error_if_not_found` is `false`, the current working directory is returned if no project directory could be found.

The macro version `@project_path` returns the project path of the current file.
"""
function project_path(path = dirname(Base.active_project()); error_if_not_found = true)::String
  orig_path = path
  isabspath(path) || (path = normpath(joinpath(pwd(), path)))
  while !isfile(joinpath(path, "Project.toml"))
    newpath = dirname(path)
    if newpath == path
        if error_if_not_found
            error("Could not find Project.toml in any parent directory of '$path'")
        else
            return pwd()
        end
    end
    path = newpath
  end
  return path
end

"""
    @project_path

Returns the path to the project directory of the current file.

    @project_path path

Returns the absolute path of a file or directory within the project directory of the current file.

### Examples

```julia
@project_path
# "/path/to/project"

@project_path db/connection.yml
# "/path/to/project/db/connection.yml"
```
Paths can be given without double quotes if no special characters are present.
The determination of the project folder is done by searching for the `Project.toml`
file in the file's directory and its parents.

Background:

Since Julia v1.11.6 precompilation is no longer executed in the directory of the
package but in a temporary directory. If it is intended to 
precompile the Genie app all paths that are executed during compile time need to
be changed to absolute paths.

This macro is intended to simplify the transition to absolute paths.
"""
macro project_path()
  project_path(dirname(String(__source__.file)))
end

macro project_path(path)
    path = expr_to_path(path)
    Sys.iswindows() && (path = replace(path, '/' => '\\'))

    d = project_path(dirname(String(__source__.file)))
    return joinpath(d, path)
end

"""
    killtask(task::Task)

Attempts to kill a task by scheduling an `InterruptException()` on it.
"""
function killtask(task::Task; retry::Integer = false, sleep_interval::Real = 0.01, wait_for_started_duration::Real = 0.1)
    # never-throwing and safe against race conditions
    sleep(wait_for_started_duration) # give the task some time to start
    if !istaskstarted(task)
        @warn "Task not started!\n consider increasing wait_for_started_duration"
        return task
    end
    while !(istaskdone(task) || istaskfailed(task)) && retry ≥ 0
        try
            schedule(task, InterruptException(), error = true)
        catch
        end
        retry -= 1
        retry ≥ 0 && sleep(sleep_interval)
    end
    return task
end

"""
    @wait
    @wait(exit_msg)
    @wait(start_msg, exit_msg)

Utility macro to pause script execution until interrupted by the user (Ctrl/Cmd+C).
In interactive sessions returns immediately.
If a cmdline argument `serve` is present, the wait is forced also in interactive sessions.
If a cmdline argument `noserve` is present, the wait is skipped even in non-interactive sessions.

### Examples

from the commandline
```
julia --project -e 'using MyApp; @wait'
```
or
```
julia --project app.jl
```
from within julia
```
push!(ARGS, "serve")
include("app.jl")
```
"""
macro wait()
    project = basename(dirname(Base.active_project()))
    :(wait_for_sigint(exit_msg = "$($project) stopped."))
end

macro wait(exit_msg)
    :(wait_for_sigint(exit_msg = $exit_msg))
end

macro wait(start_msg, exit_msg)
    :(wait_for_sigint(start_msg = $start_msg, exit_msg = $exit_msg))
end

"""
    wait_for_sigint(; start_msg::String="Press Ctrl/Cmd+C to interrupt.", exit_msg::String="Genie stopped.")

Utility function to pause script execution until interrupted by the user (Ctrl/Cmd+C).
In interactive sessions returns immediately.
If a cmdline argument `serve` is present, the wait is forced also in interactive sessions.
If a cmdline argument `noserve` is present, the wait is skipped even in non-interactive sessions.
"""
function wait_for_sigint(; start_msg::String="Press Ctrl/Cmd+C to interrupt.", exit_msg::String="Genie stopped.")
  (Base.isinteractive() && "serve" ∉ ARGS || "noserve" ∈ ARGS) && return
  
  Base.exit_on_sigint(false)   # don’t kill process immediately on Ctrl-C
  try
      isempty(start_msg) || println("\n$start_msg")
      Base.isinteractive() ? wait(Condition()) : while true
          sleep(0.5)  # interruptible version for non-interactive sessions
      end
  catch e
      if e isa InterruptException
          isempty(exit_msg) || println("\n$exit_msg\n")
      else
          rethrow()
      end
  finally
      Base.exit_on_sigint(! Base.isinteractive())  # restore default behavior
  end
end

end # module Util