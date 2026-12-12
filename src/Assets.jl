"""
Helper functions for working with frontend assets (including JS, CSS, etc files).
"""
module Assets

import Genie: Genie, Configuration, Router, WebChannels, WebThreads
import Genie: JSONParser, Util.package_version
import HTTP
import Pkg
using Compat

export include_asset, css_asset, js_asset, js_settings, css, js
export embedded, channels_script, channels_support, webthreads_script, webthreads_support
export favicon_support

@compat public package_version

### PUBLIC ###


"""
    dev_branch(package::Module) :: Union{String,Nothing}

Returns the current git branch of `package`'s source checkout, or `nothing` unless
`package` is actually dev'd -- i.e. `Pkg.dependencies()` reports it as tracking a local
path rather than a registry-resolved version. Uses Pkg's bundled LibGit2 bindings rather
than shelling out to a `git` executable, which may not be installed/on PATH.
"""
function dev_branch(package::Module) :: Union{String,Nothing}
  uuid = Base.PkgId(package).uuid
  uuid === nothing && return nothing

  info = get(Genie.Util.dependencies(), uuid, nothing)
  (info === nothing || !info.is_tracking_path) && return nothing

  try
    Pkg.LibGit2.headname(Pkg.LibGit2.GitRepo(info.source))
  catch
    nothing
  end
end


"""
    mutable struct AssetsConfig

Manages the assets configuration for the current package. Define your own instance of AssetsConfig if you want to
add support for asset management for your package through Genie.Assets.
"""
mutable struct AssetsConfig
  host::String
  package::String
  version::String
  function AssetsConfig(;
    host::String = Genie.config.base_path,
    package::Union{String,Module} = "Genie.jl",
    version::Union{String,Nothing} = nothing,
  )
    # A dev'd package (git checkout) can advance past its last tagged release, so prefer
    # the live branch name over a possibly-stale version tag whenever it's dev'd.
    if version === nothing && package isa Module
      version = dev_branch(package)
    end
    version === nothing && (version = package_version(package))
    package isa Module && (package = String(nameof(package)))
    new(host, package, version)
  end
end
function AssetsConfig(package::Module;
  host::String = Genie.config.base_path,
  version::Union{String,Nothing} = nothing)
    AssetsConfig(; host, package, version)
end
const assets_config = AssetsConfig()

function __init__()::Nothing
  # make sure the assets config is properly initialized
  assets_config.host = Genie.config.base_path
  assets_config.package = "Genie.jl"
  assets_config.version = package_version(assets_config.package)

  nothing
end

"""
    assets_config!(packages::Vector{Module}; config...) :: Nothing
    assets_config!(package::Module; config...) :: Nothing

Utility function which allows bulk configuration of the assets.

### Example

```julia
Genie.Assets.assets_config!([Genie, Stipple, StippleUI], host = "https://cdn.statically.io/gh/GenieFramework")
```
"""
function assets_config!(packages::Vector{Module}; config...) :: Nothing
  for p in packages
    package_config = getfield(p, :assets_config)

    for (k,v) in config
      setfield!(package_config, k, v)
    end
  end

  nothing
end
function assets_config!(package::Module; config...) :: Nothing
  assets_config!([package]; config...)
end


"""
    assets_config!(; config...) :: Nothing

Updates the assets configuration for the current package.
"""
function assets_config!(; config...) :: Nothing
  assets_config!([@__MODULE__]; config...)
end


"""
    reinit_assets!(packages::Vector{Module}; cache_maxage::Union{Int,Nothing} = nothing) :: Nothing

Re-runs `__init__()` for each package in `packages`, re-registering their asset file
routes (e.g. to pick up a changed `GENIE_ASSETS_CACHE_MAXAGE`). Safe to call at any time,
including repeatedly: Genie's router replaces same-named routes in place rather than
accumulating duplicates, and the asset-registration `__init__()`s of Genie/Stipple/
StippleUI/StipplePlotly only ever overwrite-by-key or dedupe-in-place the other state they
touch (themes, mixins, plugins, components) -- no manual cleanup is needed.

If `cache_maxage` is given, it's written to `ENV["GENIE_ASSETS_CACHE_MAXAGE"]` before
re-running `__init__()`, so the newly re-registered routes pick it up immediately.

### Example

```julia
Genie.Assets.reinit_assets!([Stipple, StippleUI, StipplePlotly]; cache_maxage = 3600)
```
"""
function reinit_assets!(packages::Vector{Module}; cache_maxage::Union{Int,Nothing} = nothing) :: Nothing
  cache_maxage !== nothing && (ENV["GENIE_ASSETS_CACHE_MAXAGE"] = string(cache_maxage))

  for p in packages
    Base.invokelatest(getfield(p, :__init__))
  end

  nothing
end

"""
    refresh_assets_version!(ac::AssetsConfig) :: String
    refresh_assets_version!(package::Module) :: String
    refresh_assets_version!(packages::Vector{Module}) :: Nothing

Re-derives `version` on an `AssetsConfig` (or on `package`'s/each of `packages`'s own
`assets_config`) via [`Genie.Util.package_version`](@ref), and writes it back in place.

For a `Pkg.develop`'d package this picks up the current git branch/commit (see
[`Genie.Util.dev_version`](@ref)) rather than the (possibly stale, since editing a dev'd
package's source doesn't bump its `Project.toml`) version that was resolved when the
config was first constructed -- so every asset URL generated afterwards reflects what's
actually on disk, and any already-cached copies under the old version are naturally
bypassed.

Typically called from a [`Revise.add_callback`](https://timholy.github.io/Revise.jl)
hook (`all = true`) so that `assets_config.version` stays in sync with the dev checkout
across the whole session, without requiring a restart:

```julia
using Revise
Revise.add_callback(String[], [Genie, Stipple]; all = true) do
  Genie.Assets.refresh_assets_version!([Genie, Stipple])
end
```

Safe to call at any time, including repeatedly, and independently of
[`reinit_assets!`](@ref) (which handles route re-registration and
`GENIE_ASSETS_CACHE_MAXAGE`, an orthogonal concern).
"""
function refresh_assets_version!(ac::AssetsConfig) :: String
  ac.version = Genie.Util.package_version(ac.package)
end

function refresh_assets_version!(package::Module) :: String
  refresh_assets_version!(getfield(package, :assets_config))
end

function refresh_assets_version!(packages::Vector{Module}) :: Nothing
  for p in packages
    refresh_assets_version!(getfield(p, :assets_config))
  end

  nothing
end

"""
    external_assets(host::String) :: Bool
    external_assets(ac::AssetsConfig) :: Bool
    external_assets() :: Bool

Returns true if the current package is using external assets.
"""
function external_assets(host::String) :: Bool
  startswith(host, "http")
end
function external_assets(ac::AssetsConfig) :: Bool
  external_assets(ac.host)
end
function external_assets() :: Bool
  external_assets(assets_config)
end


"""
    asset_path(; file::String, host::String = Genie.config.base_path, package::String = "", version::String = "",
                  prefix::String = "assets", type::String = "", path::String = "", min::Bool = false,
                  ext::String = "", skip_ext::Bool = false, query::String = "") :: String
    asset_path(file::String; kwargs...) :: String
    asset_path(ac::AssetsConfig, tp::Union{Symbol,String}; type::String = string(tp), path::String = "",
                    file::String = "", ext::String = "", skip_ext::Bool = false, query::String = "") :: String

Generates the path to an asset file.
"""
function asset_path(; file::String, host::String = Genie.config.base_path, package::String = "", version::String = "",
                      prefix::String = "assets", type::String = "$(split(file, '.')[end])", path::String = "", min::Bool = false,
                      ext::String = "$(endswith(file, type) ? "" : ".$type")", skip_ext::Bool = false, query::String = ""
) :: String
  host = strip(host, '/')  * '/'
  path = strip(path, '/')
  external = external_assets(host)
  external || startswith(host, '/') || (host = "/$host")
  package_version = join(filter(!isempty, [package, version]), external ? '@' : '/')
  assetpath = string(
    host,
    join(filter(!isempty, [package_version, prefix, type, path, file*(min ? ".min" : "")*(skip_ext ? "" : ext)]), '/'),
    query
  )
  return external ? assetpath : lowercase(assetpath)
end
function asset_path(file::String; kwargs...) :: String
  asset_path(; file, kwargs...)
end
function asset_path(ac::AssetsConfig, tp::Union{Symbol,String}; type::String = string(tp), path::String = "",
                    file::String = "", ext::String = ".$type", skip_ext::Bool = false, query::String = "") :: String
  asset_path(host = ac.host, package = ac.package, version = ac.version, type = type, path = path, file = file,
              ext = ext, skip_ext = skip_ext, query = query)
end


"""
    asset_route(; file::String, package::String = "", version::String = "", prefix::String = "assets",
                  type::String = "", path::String = "", min::Bool = false,
                  ext::String = "", skip_ext::Bool = false, query::String = "") :: String
    asset_route(file::String; kwargs...) :: String
    asset_route(ac::AssetsConfig, tp::Union{Symbol,String}; type::String = string(tp), path::String = "",
                file::String = "", ext::String = "", skip_ext::Bool = false, query::String = "") :: String

Generates the route to an asset file.
"""
function asset_route(; file::String, package::String = "", version::String = "", prefix::String = "assets",
                      type::String = "$(split(file, '.')[end])", path::String = "", min::Bool = false,
                      ext::String = "$(endswith(file, type) ? "" : ".$type")", skip_ext::Bool = false, query::String = "") :: String
  path = strip(path, '/')

  string(
    '/',
    join(filter(!isempty, [package, version, prefix, type, path, file*(min ? ".min" : "")*(skip_ext ? "" : ext)]), '/'),
    query
  ) |> lowercase
end
function asset_route(file::String; kwargs...) :: String
  asset_route(; file, kwargs...)
end
function asset_route(ac::AssetsConfig, tp::Union{Symbol,String}; type::String = string(tp), path::String = "",
                    file::String = "", ext::String = ".$type", skip_ext::Bool = false, query::String = "",
                    kwds...) :: String
  asset_route(; package = ac.package, version = ac.version, type = type, path = path, file = file,
              ext = ext, skip_ext = skip_ext, query = query, kwds...)
end


"""
    asset_file(; cwd = "", file::String, path::String = "", type::String = "", prefix::String = "assets",
                  ext::String = "", min::Bool = false, skip_ext::Bool = false) :: String

Generates the file system path to an asset file.
"""
function asset_file(; cwd = "", file::String, path::String = "", type::String = "$(split(file, '.')[end])", prefix::String = "assets",
                      ext::String = "$(endswith(file, type) ? "" : ".$type")", min::Bool = false, skip_ext::Bool = false) :: String
  joinpath(filter(!isempty, [cwd, prefix, type, path, file*(min ? ".min" : "")*(skip_ext ? "" : ext)])...) |> normpath
end


"""
    include_asset(asset_type::Union{String,Symbol}, file_name::Union{String,Symbol}) :: String

Returns the path to an asset. `asset_type` can be one of `:js`, `:css`. The `file_name` should not include the extension.
"""
function include_asset(asset_type::Union{String,Symbol}, file_name::Union{String,Symbol}; min::Bool = false) :: String
  asset_path(type = string(asset_type), file = string(file_name); min)
end


"""
    css_asset(file_name::String) :: String

Path to a css asset. The `file_name` should not include the extension.
"""
function css_asset(file_name::String; min::Bool = false) :: String
  include_asset(:css, file_name; min)
end
const css = css_asset


"""
    js_asset(file_name::String) :: String

Path to a js asset. `file_name` should not include the extension.
"""
function js_asset(file_name::String; min::Bool = false) :: String
  include_asset(:js, file_name; min)
end
const js = js_asset


const js_literal = ["js:|", "|_"]
function jsliteral(val) :: String
  "$(js_literal[1])$val$(js_literal[2])"
end

"""
    js_settings(channel::String = Genie.config.webchannels_default_route) :: String

Sets up a `window.Genie.Settings` JavaScript object which exposes relevant Genie app settings from `Genie.config`
"""
function js_settings(channel::String = Genie.config.webchannels_default_route) :: String
  settings = JSONParser.json(Dict(
    :server_host                      => Genie.config.server_host,
    :server_port                      => Genie.config.server_port,

    :websockets_protocol              => Genie.config.websockets_protocol === nothing ? jsliteral("window.location.protocol.replace('http', 'ws')") : Genie.config.websockets_protocol,
    :websockets_host                  => Genie.config.websockets_host,
    :websockets_exposed_host          => Genie.config.websockets_exposed_host === nothing ? jsliteral("window.location.hostname") : Genie.config.websockets_exposed_host,
    :websockets_port                  => Genie.config.websockets_port,
    :websockets_exposed_port          => Genie.config.websockets_exposed_port === nothing ? jsliteral("window.location.port") : Genie.config.websockets_exposed_port,
    :websockets_base_path             => Genie.config.websockets_base_path,

    :webchannels_default_route        => channel,
    :webchannels_subscribe_channel    => Genie.config.webchannels_subscribe_channel,
    :webchannels_unsubscribe_channel  => Genie.config.webchannels_unsubscribe_channel,
    :webchannels_autosubscribe        => Genie.config.webchannels_autosubscribe,
    :webchannels_eval_command         => Genie.config.webchannels_eval_command,
    :webchannels_base64_marker        => Genie.config.webchannels_base64_marker,
    :webchannels_timeout              => Genie.config.webchannels_timeout,
    :webchannels_keepalive_frequency  => Genie.config.webchannels_keepalive_frequency,
    :webchannels_keepalive_timeout    => Genie.config.webchannels_keepalive_timeout,
    :webchannels_server_gone_alert_timeout => Genie.config.webchannels_server_gone_alert_timeout,
    :webchannels_connection_attempts => Genie.config.webchannels_connection_attempts,
    :webchannels_reconnect_delay     => Genie.config.webchannels_reconnect_delay,
    :webchannels_subscription_trials => Genie.config.webchannels_subscription_trials,
    :webchannels_show_alert          => Genie.config.webchannels_show_alert,
    :webchannels_alert_overlay       => Genie.config.webchannels_alert_overlay,

    :webthreads_default_route         => channel,
    :webthreads_js_file               => Genie.config.webthreads_js_file,
    :webthreads_pull_route            => Genie.config.webthreads_pull_route,
    :webthreads_push_route            => Genie.config.webthreads_push_route,

    :base_path                        => Genie.config.base_path,
    :env                              => Genie.env(),
  ))

  if contains(settings, js_literal[1])
    settings = replace(settings, "\"$(js_literal[1])"=>"")
    settings = replace(settings, "$(js_literal[2])\""=>"")
  end

  """
  window.Genie = {};
  Genie.Settings = $settings;
  """
end


"""
    embeded(path::String) :: String

Reads and outputs the file at `path`.
"""
function embedded(path::String) :: String
  read(joinpath(path) |> normpath, String)
end


"""
    embeded_path(path::String) :: String

Returns the path relative to Genie's root package dir.
"""
function embedded_path(path::String) :: String
  joinpath(@__DIR__, "..", path) |> normpath
end

"""
    default_cache_control() :: Union{String,Nothing}

The `Cache-Control` header value `add_fileroute` falls back to when a caller doesn't pass
one explicitly. Controlled by the `GENIE_ASSETS_CACHE_MAXAGE` env var (max-age in seconds);
unset or empty means no `Cache-Control` header is added, preserving prior behaviour.
"""
function default_cache_control() :: Union{String,Nothing}
  maxage = get(ENV, "GENIE_ASSETS_CACHE_MAXAGE", "")
  isempty(maxage) ? nothing : "public, max-age=$maxage"
end

"""
    add_fileroute(assets_config::Genie.Assets.AssetsConfig, filename::AbstractString;
      basedir = pwd(),
      type::Union{Nothing, String} = nothing,
      content_type::Union{Nothing, Symbol} = nothing,
      ext::Union{Nothing, String} = nothing,
      named::Union{Symbol, Nothing} = nothing,
      cache_control::Union{String, Nothing} = default_cache_control(),
      headers = HTTP.Headers(),
      path::String = "", kwargs...)

Registers a Genie route that serves `filename` as a static asset, embedding its contents
in the response at request time. The route path is derived from `assets_config` and
`filename` via [`asset_path`](@ref), while the file itself is read from disk (relative to
`basedir`) via [`asset_file`](@ref) and [`embedded`](@ref).

### Arguments
- `assets_config`: the `AssetsConfig` (host/package/version) used to build the route path.
- `filename`: name of the file to serve; its extension is used to infer `type` and `content_type` unless they are explicitly provided.
- `basedir`: directory the file is resolved from on disk (defaults to the current working directory).
- `type`: asset type/subfolder (e.g. `"js"`, `"css"`); defaults to the file's extension.
- `content_type`: response `Content-Type`, inferred from `type` when not given (`:javascript`, `:css`, an image/video type for known extensions, or `:binary` as a fallback for anything else).
- `ext`: file extension to use when resolving the file path, if different from `filename`'s own extension.
- `named`: optional route name passed through to `Genie.Router.route`.
- `cache_control`: sets the `Cache-Control` response header; defaults to [`default_cache_control`](@ref) (env-var controlled) when not given.
- `headers`: base `HTTP.Headers` to send with the response; `cache_control` is appended to these.
- `path`: extra path segment inserted between the asset type and the filename, both in the route and when locating the file.
- `kwargs...`: forwarded to `asset_path` (e.g. `host`, `package`, `version`, `min`, `skip_ext`, `query`).

# Example

```
add_fileroute(StippleUI.assets_config, "Sortable.min.js")
add_fileroute(StippleUI.assets_config, "vuedraggable.umd.min.js")
add_fileroute(StippleUI.assets_config, "vuedraggable.umd.min.js.map", type = "js")
add_fileroute(StippleUI.assets_config, "QSortableTree.js")

draggabletree_deps() = [
  script(src = "/stippleui.jl/master/assets/js/sortable.min.js")
  script(src = "/stippleui.jl/master/assets/js/vuedraggable.umd.min.js")
  script(src = "/stippleui.jl/master/assets/js/qsortabletree.js")
]
Stipple.DEPS[:qdraggabletree] = draggabletree_deps
```
"""
function infer_content_type(type::AbstractString) :: Symbol
  if type == "js"
    :javascript
  elseif type == "css"
    :css
  elseif type in ["jpg", "jpeg", "svg", "mov", "avi", "png", "gif", "tif", "tiff"]
    Symbol(type)
  else
    :binary
  end
end

function add_fileroute(assets_config::Genie.Assets.AssetsConfig, filename::AbstractString;
  basedir = pwd(),
  type::Union{Nothing, String} = nothing,
  content_type::Union{Nothing, Symbol} = nothing,
  ext::Union{Nothing, String} = nothing,
  named::Union{Symbol, Nothing} = nothing,
  cache_control::Union{String, Nothing} = default_cache_control(),
  headers = HTTP.Headers(),
  path::String = "", kwargs...)

  file, ex = splitext(filename)
  ext = isnothing(ext) ? ex : ext
  type = isnothing(type) ? ex[2:end] : type

  content_type = isnothing(content_type) ? infer_content_type(type) : content_type

  # assert Header type
  headers = HTTP.Headers(headers)
  cache_control !== nothing && HTTP.setheader!(headers, "Cache-Control" => cache_control)

  Genie.Router.route(Genie.Assets.asset_path(assets_config, type; file, ext, path, kwargs...); named) do
    Genie.Renderer.WebRenderable(
      body = Genie.Assets.embedded(Genie.Assets.asset_file(cwd=basedir; type, file, path));
      content_type, headers
    ) |> Genie.Renderer.respond
  end
end

"""
    add_fileroute(route::String, filename::AbstractString;
      basedir = pwd(),
      content_type::Union{Nothing, Symbol} = nothing,
      named::Union{Symbol, Nothing} = nothing,
      cache_control::Union{String, Nothing} = default_cache_control(),
      headers = HTTP.Headers())

Registers a Genie route at the literal `route` path that serves `filename` (resolved as
`joinpath(basedir, filename)`) as a static asset. Unlike the `AssetsConfig`-based method,
`route` is used verbatim -- there's no `assets/<type>/` path convention or package
host/version involved. Useful for exposing an individual file (e.g. a document) at a
specific URL with its own caching behaviour.

`cache_control` defaults to [`default_cache_control`](@ref) (the `GENIE_ASSETS_CACHE_MAXAGE`
env var) like the other method, but since this method targets one specific route rather
than a whole package's assets, passing `cache_control` explicitly here is the way to give
that one route a `Cache-Control` different from the general setting -- including
`cache_control = nothing` to suppress the header for just this route.

### Example

```
add_fileroute("/docs/handbook.pdf", "handbook.pdf"; basedir = "files", cache_control = "no-cache")
```
"""
function add_fileroute(route::String, filename::AbstractString;
  basedir = pwd(),
  content_type::Union{Nothing, Symbol} = nothing,
  named::Union{Symbol, Nothing} = nothing,
  cache_control::Union{String, Nothing} = default_cache_control(),
  headers = HTTP.Headers())

  _, ext = splitext(filename)
  content_type = isnothing(content_type) ? infer_content_type(ext[2:end]) : content_type

  headers = HTTP.Headers(headers)
  cache_control !== nothing && HTTP.setheader!(headers, "Cache-Control" => cache_control)

  filepath = joinpath(basedir, filename)

  Genie.Router.route(route; named) do
    Genie.Renderer.WebRenderable(
      body = Genie.Assets.embedded(filepath);
      content_type, headers
    ) |> Genie.Renderer.respond
  end
end

"""
    channels_js() :: String

Outputs the unmodified contents of the `channels.js` file included with the Genie package.

This content is static for a given Genie version, so unlike [`channels_config`](@ref) it
can be served with long-lived caching headers -- see [`channels_route`](@ref).
"""
function channels_js() :: String
  embedded(Genie.Assets.asset_file(cwd=normpath(joinpath(@__DIR__, "..")), type = "js", file = "channels"))
end


"""
    channels_config(channel::AbstractString = Genie.config.webchannels_default_route) :: String

Outputs the `window.Genie.Settings` JavaScript object that [`channels_js`](@ref) relies on.

Unlike `channels_js`, this depends on the request/configuration (e.g. `channel`), so it
must not be cached.
"""
function channels_config(channel::AbstractString = Genie.config.webchannels_default_route) :: String
  js_settings(channel)
end


"""
    channels(channel::AbstractString = Genie.config.webchannels_default_route) :: String

Outputs the `channels.js` file included with the Genie package, prefixed with its
`window.Genie.Settings` configuration object.

This bundles [`channels_config`](@ref) and [`channels_js`](@ref) together for inline
embedding (e.g. [`channels_script`](@ref)); [`channels_route`](@ref) serves them as two
separate assets so the static part can be cached independently.
"""
function channels(channel::AbstractString = Genie.config.webchannels_default_route) :: String
  string(channels_config(channel), channels_js())
end


"""
    keepalive() :: String

Outputs the `keepalive.js` file included with the Genie package.
"""
function keepalive() :: String
  embedded(Genie.Assets.asset_file(cwd=normpath(joinpath(@__DIR__, "..")), type = "js", file = "keepalive"))
end


"""
    keepalive_script() :: String

Outputs the keepalive JavaScript content within `<script>...</script>` tags, for embedding into the page.
"""
function keepalive_script() :: String
  string("<script>\n", keepalive(), "\n</script>")
end


"""
    channels_script(channel::AbstractString = Genie.config.webchannels_default_route) :: String

Outputs the channels JavaScript content within `<script>...</script>` tags, for embedding into the page.
"""
function channels_script(channel::AbstractString = Genie.config.webchannels_default_route) :: String
  keepalive_content = (Genie.config.webchannels_keepalive_frequency > 0) ? "\n$(keepalive())\n" : ""
"""
<script>
$(channels(channel))$(keepalive_content)</script>
"""
end


"""
    channels_subscribe(channel::AbstractString = Genie.config.webchannels_default_route) :: Nothing

Registers subscription and unsubscription channels for `channel`.
"""
function channels_subscribe(channel::AbstractString = Genie.config.webchannels_default_route) :: Nothing
  Router.channel("/$(channel)/$(Genie.config.webchannels_subscribe_channel)") do
    WebChannels.subscribe(Genie.Requests.wsclient(), channel)

    "Subscription: OK"
  end

  Router.channel("/$(channel)/$(Genie.config.webchannels_unsubscribe_channel)", named = Symbol(channel)) do
    WebChannels.unsubscribe(Genie.Requests.wsclient(), channel)
    WebChannels.unsubscribe_disconnected_clients()
    Genie.Router.delete_channel!(Symbol(channel))

    "Unsubscription: OK"
  end

  nothing
end


function assets_endpoint(f::Function = Genie.Assets.asset_path) :: String
  f(assets_config, :js, file = Genie.config.webchannels_js_file, skip_ext = true)
end


"""
    channels_config_js_file() :: String

The file name used for the `channels_config.js` asset -- the `channels.js` file name
(from `Genie.config.webchannels_js_file`) with a `_config` suffix inserted before the
extension.
"""
function channels_config_js_file() :: String
  name, ext = splitext(Genie.config.webchannels_js_file)
  string(name, "_config", ext)
end


function channels_config_endpoint(f::Function = Genie.Assets.asset_path) :: String
  f(assets_config, :js, file = channels_config_js_file(), skip_ext = true)
end


function keepalive_endpoint(f::Function = Genie.Assets.asset_path) :: String
  f(assets_config, :js, file = "keepalive.js", skip_ext = true)
end


"""
    keepalive_route() :: Nothing

Registers a route serving the static, cacheable [`keepalive`](@ref) content via
[`add_fileroute`](@ref) -- the same mechanism (and `Cache-Control` handling, via
[`default_cache_control`](@ref)) used for every other static JS dependency.

Only registered when `Genie.config.webchannels_keepalive_frequency > 0`, matching the
condition under which `channels.js` attempts to initialize keepalive.
"""
function keepalive_route() :: Nothing
  if ! external_assets() && Genie.config.webchannels_keepalive_frequency > 0
    add_fileroute(assets_config, "keepalive.js"; basedir = normpath(joinpath(@__DIR__, "..")))
  end

  nothing
end


"""
    keepalive_script_tag() :: String

Returns the `<script>` tag for the [`keepalive`](@ref) content backed by [`keepalive_route`](@ref)
(or an inline `<script>` tag when `external_assets()`), or an empty string when keepalive is
disabled (`Genie.config.webchannels_keepalive_frequency == 0`).

Call [`keepalive_route`](@ref) first to register the backing route.
"""
function keepalive_script_tag() :: String
  Genie.config.webchannels_keepalive_frequency == 0 && return ""

  external_assets() ? keepalive_script() : Genie.Renderer.Html.script(src = keepalive_endpoint(), defer = true)
end


"""
    channels_route(channel::AbstractString = Genie.config.webchannels_default_route) :: Nothing

Registers the routes backing [`channels_script_tag`](@ref): one serving the static,
cacheable [`channels_js`](@ref) content via [`add_fileroute`](@ref) (`Cache-Control` set
per [`default_cache_control`](@ref) if configured, same as every other static JS
dependency), and one serving the small, per-request [`channels_config`](@ref) content,
which must not be cached since it depends on `channel`/the live server configuration.

Note this does not register [`keepalive_route`](@ref) -- callers that need keepalive
(e.g. [`channels_support`](@ref)) must wire it up themselves, since some consumers (e.g.
Stipple) already manage the `keepalive.js` asset on their own.
"""
function channels_route(channel::AbstractString = Genie.config.webchannels_default_route) :: Nothing
  if ! external_assets()
    add_fileroute(assets_config, Genie.config.webchannels_js_file; basedir = normpath(joinpath(@__DIR__, "..")))

    Router.route(channels_config_endpoint(Genie.Assets.asset_route)) do
      Genie.Renderer.Js.js(channels_config(channel))
    end
  end

  nothing
end


function channels_script_tag(channel::AbstractString = Genie.config.webchannels_default_route) :: String
  if ! external_assets()
    string(
      Genie.Renderer.Html.script(src = channels_config_endpoint(), defer = true),
      Genie.Renderer.Html.script(src = assets_endpoint(), defer = true)
    )
  else
    Genie.Renderer.Html.script([channels(channel)], defer = true)
  end
end


"""
    channels_support(channel = Genie.config.webchannels_default_route) :: String

Provides full web channels support, setting up routes for loading support JS files, web sockets subscription and
returning the `<script>` tag(s) for including the linked JS file(s) into the web page.

Also wires up [`keepalive_route`](@ref) and [`keepalive_script_tag`](@ref) when
`Genie.config.webchannels_keepalive_frequency > 0`, so apps using this convenience
function get keepalive support out of the box. Consumers that compose
[`channels_route`](@ref) / [`channels_script_tag`](@ref) directly instead of calling this
function (e.g. Stipple) are responsible for calling [`keepalive_route`](@ref) /
[`keepalive_script_tag`](@ref) themselves if they need keepalive support, to avoid
registering/serving `keepalive.js` twice.
"""
function channels_support(channel::AbstractString = Genie.config.webchannels_default_route) :: String
  channels_route(channel)
  channels_subscribe(channel)
  keepalive_route()

  string(channels_script_tag(channel), keepalive_script_tag())
end


######## WEB THREADS


"""
    webthreads() :: String

Outputs the webthreads.js file included with the Genie package
"""
function webthreads(channel::String = Genie.config.webthreads_default_route) :: String
  string(js_settings(channel),
          embedded(Genie.Assets.asset_file(cwd=normpath(joinpath(@__DIR__, "..")), file="pollymer.js")),
          embedded(Genie.Assets.asset_file(cwd=normpath(joinpath(@__DIR__, "..")), file="webthreads.js")))
end


"""
    webthreads_script() :: String

Outputs the channels JavaScript content within `<script>...</script>` tags, for embedding into the page.
"""
function webthreads_script(channel::String = Genie.config.webthreads_default_route) :: String
"""
<script>
$(webthreads(channel))
</script>
"""
end


"""
    function webthreads_subscribe(channel) :: Nothing

Registers subscription and unsubscription routes for `channel`.
"""
function webthreads_subscribe(channel::String = Genie.config.webthreads_default_route) :: Nothing
  Router.route("/$(channel)/$(Genie.config.webchannels_subscribe_channel)", method = Router.GET) do
    WebThreads.subscribe(Genie.Requests.wtclient(), channel)

    "Subscription: OK"
  end

  Router.route("/$(channel)/$(Genie.config.webchannels_unsubscribe_channel)", method = Router.GET, named = Symbol(channel)) do
    WebThreads.unsubscribe(Genie.Requests.wtclient(), channel)
    WebThreads.unsubscribe_disconnected_clients()
    Genie.Router.delete_channel!(Symbol(channel))

    "Unsubscription: OK"
  end

  nothing
end


"""
    function webthreads_push_pull(channel) :: Nothing

Registers push and pull routes for `channel`.
"""
function webthreads_push_pull(channel::String = Genie.config.webthreads_default_route) :: Nothing
  Router.route("/$(channel)/$(Genie.config.webthreads_pull_route)", method = Router.POST) do
    WebThreads.pull(Genie.Requests.wtclient(), channel)
  end

  Router.route("/$(channel)/$(Genie.config.webthreads_push_route)", method = Router.POST) do
    WebThreads.push(Genie.Requests.wtclient(), channel, Router.params(Genie.Router.PARAMS_RAW_PAYLOAD))
  end

  nothing
end


function webthreads_endpoint(channel::String = Genie.config.webthreads_default_route) :: String
  Genie.Assets.asset_path(assets_config, :js, file = Genie.config.webthreads_js_file, path = channel, skip_ext = true)
end


function webthreads_route(channel::String = Genie.config.webthreads_default_route) :: Nothing
  if ! external_assets()
    Router.route(webthreads_endpoint()) do
      Genie.Renderer.Js.js(webthreads(channel))
    end
  end

  nothing
end


function webthreads_script_tag(channel::String = Genie.config.webthreads_default_route) :: String
  if ! external_assets()
    Genie.Renderer.Html.script(src="$(Genie.config.base_path)$(webthreads_endpoint())")
  else
    Genie.Renderer.Html.script([webthreads(channel)])
  end
end


"""
    webthreads_support(channel = Genie.config.webthreads_default_route) :: String

Provides full web channels support, setting up routes for loading support JS files, web sockets subscription and
returning the `<script>` tag for including the linked JS file into the web page.
"""
function webthreads_support(channel::String = Genie.config.webthreads_default_route) :: String
  webthreads_route(channel)
  webthreads_subscribe(channel)
  webthreads_push_pull(channel)
  webthreads_script_tag(channel)
end


#######


"""
    favicon_support() :: String

Outputs the `<link>` tag for referencing the favicon file embedded with Genie.
"""
function favicon_support() :: String
  Router.route("/favicon.ico") do
    Genie.Renderer.respond(
      Genie.Renderer.WebRenderable(
        body = embedded(joinpath(@__DIR__, "..", "files", "new_app", "public", "favicon.ico") |> normpath |> abspath),
        content_type = :favicon
      )
    )
  end

  "<link rel=\"icon\" type=\"image/x-icon\" href=\"$(Genie.config.base_path)$(endswith(Genie.config.base_path, '/') ? "" : "/")favicon.ico\" />"
end

end
