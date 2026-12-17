@testitem "Compiled route regexes are cached" setup=[GenieTestSetup] begin
  using Genie, Genie.Router

  parsed, names, types = Genie.Router.parse_route("/rxcache/:id/items/:name")
  regex = Genie.Router.compiled_route_regex(parsed)

  @test regex isa Regex
  @test Genie.Router.compiled_route_regex(parsed) === regex
  @test Genie.Router.compiled_route_regex(SubString(parsed, 1)) === regex

  m = match(regex, "/rxcache/42/items/foo")
  @test m !== nothing && m[:id] == "42" && m[:name] == "foo"
  @test match(regex, "/rxcache/42/items") === nothing
  @test match(regex, "/prefix/rxcache/42/items/foo") === nothing   # anchored at the start ...
  @test match(regex, "/rxcache/42/items/foo/more") === nothing     # ... and at the end

  # an invalid route gives nothing and is not cached
  @test Genie.Router.compiled_route_regex("/rxcache-broken(") === nothing
  @test ! haskey(Genie.Router.ROUTE_REGEX_CACHE, "/rxcache-broken(")
end

@testitem "Parsed routes are cached without parsing again" setup=[GenieTestSetup] begin
  using Genie, Genie.Router

  path = "/rxcache-parse/:id/:name"
  first_result = Genie.Router.cached_parse_route(path; context = @__MODULE__)
  @test first_result == Genie.Router.parse_route(path; context = @__MODULE__)
  @test Genie.Router.cached_parse_route(path; context = @__MODULE__) === first_result

  # a cache hit must not parse again (it used to, because the default of `get!` was evaluated eagerly)
  Genie.Router.cached_parse_route(path; context = @__MODULE__)
  parse_alloc = minimum(@allocated(Genie.Router.parse_route(path; context = @__MODULE__)) for _ in 1:5)
  cached_alloc = minimum(@allocated(Genie.Router.cached_parse_route(path; context = @__MODULE__)) for _ in 1:5)
  @test cached_alloc < parse_alloc / 2
end

@testitem "Routing with cached regexes" setup=[GenieTestSetup] begin
  using Genie, Genie.Router

  route("/rxcache-route/:id::Int/:name", named = :rxcache_route) do
    "$(params(:id) + 1)-$(params(:name))"
  end

  route("/rxcache-broken(", named = :rxcache_broken) do
    "never"
  end

  try
    body(path) = String(HTTP.request("GET", "http://127.0.0.1:$PORT$path"; status_exception = false).body)

    # repeated requests (cache hits) give the same results, also next to an invalid route
    for i in 1:3
      @test body("/rxcache-route/$i/x") == "$(i + 1)-x"
    end
    @test HTTP.request("GET", "http://127.0.0.1:$PORT/rxcache-route/abc/x"; status_exception = false).status != 200
    @test HTTP.request("GET", "http://127.0.0.1:$PORT/rxcache-nothing"; status_exception = false).status == 404
  finally
    Genie.Router.delete!(:rxcache_route)
    Genie.Router.delete!(:rxcache_broken)
  end
end

@testitem "Cached regexes can be used from several tasks at once" setup=[GenieTestSetup] begin
  using Genie, Genie.Router

  parsed, = Genie.Router.parse_route("/rxcache-tasks/:id")
  n = 20_000

  tasks = [Threads.@spawn begin
            wrong = 0
            for i in 1:n
              regex = Genie.Router.compiled_route_regex(parsed)
              m = match(regex, "/rxcache-tasks/$t-$i")
              (m === nothing || m[:id] != "$t-$i" || occursin(regex, "/other/$i")) && (wrong += 1)
            end
            wrong
          end for t in 1:8]

  @test sum(fetch.(tasks)) == 0
end
