@testitem "serve_static_file accepts route params" setup=[GenieTestSetup] begin
  using Genie, Genie.Router

  mktempdir() do root
    mkpath(joinpath(root, "css"))
    write(joinpath(root, "css", "app.css"), "body{}")

    response = serve_static_file(SubString("css/app.css"); root)
    @test response.status == 200
    @test String(response.body) == "body{}"

    @test serve_static_file(SubString("css/nope.css"); root).status == 404
  end
end

@testitem "Route serving static files from a custom folder" setup=[GenieTestSetup] begin
  using Genie, Genie.Router

  mktempdir() do tmp
    root = joinpath(tmp, "dist")
    mkpath(joinpath(root, "assets", "css"))
    write(joinpath(root, "index.html"), "<h1>dist</h1>")
    write(joinpath(root, "assets", "css", "app.css"), "body{}")
    write(joinpath(tmp, "secret.txt"), "secret")

    route("/custom-static/:path#.+", named = :custom_static) do
      serve_static_file(params(:path); root)
    end

    get(path) = HTTP.request("GET", "http://127.0.0.1:$PORT$path"; status_exception = false)

    response = get("/custom-static/index.html")
    @test response.status == 200
    @test String(response.body) == "<h1>dist</h1>"
    @test HTTP.header(response, "Content-Type") == "text/html"

    response = get("/custom-static/assets/css/app.css")
    @test response.status == 200
    @test String(response.body) == "body{}"
    @test HTTP.header(response, "Content-Type") == "text/css"

    @test get("/custom-static/assets/css/nope.css").status == 404
    @test get("/custom-static/%2e%2e/secret.txt").status == 401

    Router.delete!(:custom_static)
  end
end
