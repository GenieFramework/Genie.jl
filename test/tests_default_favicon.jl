@testitem "Default favicon" setup=[GenieTestSetup] begin
  using Genie, HTTP

  bundled = read(joinpath(pkgdir(Genie), "files", "new_app", "public", "favicon.ico"))

  # remove the favicon routes of the other test items in this process, and restore them at the end
  removed_routes = filter(r -> r.path == "/favicon.ico", Genie.Router.routes())
  foreach(r -> Genie.Router.delete!(r.name), removed_routes)

  mktempdir() do docroot
    original_docroot = Genie.config.server_document_root
    Genie.config.server_document_root = docroot

    try
      response = HTTP.get("http://localhost:$PORT/favicon.ico"; status_exception = false)

      @test response.status == 200
      @test startswith(HTTP.header(response, "Content-Type"), "image/")
      @test response.body == bundled

      # HEAD requests are answered like GET requests, without the body
      response = HTTP.head("http://localhost:$PORT/favicon.ico"; status_exception = false)

      @test response.status == 200
      @test startswith(HTTP.header(response, "Content-Type"), "image/")
      @test isempty(response.body)

      response = HTTP.get("http://localhost:$PORT/favicon.ico?v=1"; status_exception = false)

      @test response.status == 200
      @test response.body == bundled

      response = HTTP.get("http://localhost:$PORT/img/favicon.ico"; status_exception = false)

      @test response.status == 404

      write(joinpath(docroot, "favicon.ico"), "app favicon")
      response = HTTP.get("http://localhost:$PORT/favicon.ico"; status_exception = false)

      @test response.status == 200
      @test String(response.body) == "app favicon"
    finally
      Genie.config.server_document_root = original_docroot
      foreach(Genie.Router.route, removed_routes)
    end
  end
end

@testitem "Default favicon does not shadow a route" setup=[GenieTestSetup] begin
  using Genie, HTTP

  route("/favicon.ico", named = :app_favicon) do
    "route favicon"
  end

  response = HTTP.get("http://localhost:$PORT/favicon.ico"; status_exception = false)

  @test response.status == 200
  @test String(response.body) == "route favicon"

  Genie.Router.delete!(:app_favicon)
end

@testitem "Default favicon through route_request" setup=[GenieTestSetup] begin
  using Genie, HTTP

  bundled = read(joinpath(pkgdir(Genie), "files", "new_app", "public", "favicon.ico"))

  removed_routes = filter(r -> r.path == "/favicon.ico", Genie.Router.routes())
  foreach(r -> Genie.Router.delete!(r.name), removed_routes)

  original_docroot = Genie.config.server_document_root
  Genie.config.server_document_root = mktempdir()

  try
    # calls the router directly, without a server
    request(method, target) = Genie.Router.route_request(HTTP.Request(method, target), HTTP.Response())

    response = request("GET", "/favicon.ico")
    @test response.status == 200
    @test Vector{UInt8}(response.body) == bundled

    response = request("HEAD", "/favicon.ico?v=2")
    @test response.status == 200
    @test isempty(response.body)

    @test request("GET", "/img/favicon.ico").status == 404
    @test request("POST", "/favicon.ico").status == 404

    route("/favicon-route-request", named = :favicon_route_request) do
      "matched"
    end

    @test String(request("GET", "/favicon-route-request").body) == "matched"
    Genie.Router.delete!(:favicon_route_request)
  finally
    Genie.config.server_document_root = original_docroot
    foreach(Genie.Router.route, removed_routes)
  end
end
