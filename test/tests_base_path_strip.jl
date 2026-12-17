@testitem "base_path is not stripped from incoming requests by default" setup=[GenieTestSetup] begin
  route("/hello") do
    "hello"
  end

  Genie.config.base_path = "/proxy/8000"

  try
    @test Genie.config.base_path_strip == false
    @test HTTP.get("http://127.0.0.1:$PORT/hello").status == 200
    @test String(HTTP.get("http://127.0.0.1:$PORT/proxy/8000/hello"; status_exception = false).body) != "hello"
  finally
    Genie.config.base_path = ""
  end
end

@testitem "base_path_strip removes base_path from incoming requests" setup=[GenieTestSetup] begin
  route("/", named = :root) do
    "root"
  end

  route("/hello/:name", named = :hello) do
    "hello $(params(:name)) $(params(:q, "-"))"
  end

  route("/submit", method = POST) do
    "posted $(params(:a, "-"))"
  end

  Genie.config.base_path = "/proxy/8000"
  Genie.config.base_path_strip = true

  try
    body(path) = String(HTTP.get("http://127.0.0.1:$PORT$path").body)

    @test body("/proxy/8000") == "root"
    @test body("/proxy/8000/") == "root"
    @test body("/proxy/8000?q=1") == "root"
    @test body("/proxy/8000/hello/bob") == "hello bob -"
    @test body("/proxy/8000/hello/bob?q=1") == "hello bob 1"
    @test body(Genie.Router.linkto(:hello, name = "bob")) == "hello bob -"

    response = HTTP.post("http://127.0.0.1:$PORT/proxy/8000/submit",
                          ["Content-Type" => "application/x-www-form-urlencoded"], "a=1")
    @test String(response.body) == "posted 1"

    # requests without the prefix keep working
    @test body("/hello/bob") == "hello bob -"

    # the prefix only matches whole path segments
    @test String(HTTP.get("http://127.0.0.1:$PORT/proxy/80001/hello/bob"; status_exception = false).body) != "hello bob -"

    Genie.config.base_path = "proxy/8000/"
    @test body("/proxy/8000/hello/bob") == "hello bob -"
  finally
    Genie.config.base_path = ""
    Genie.config.base_path_strip = false
  end
end

@testitem "base_path_strip serves static files under base_path" setup=[GenieTestSetup] begin
  document_root = Genie.config.server_document_root
  Genie.config.server_document_root = mktempdir()
  mkpath(joinpath(Genie.config.server_document_root, "css"))
  write(joinpath(Genie.config.server_document_root, "css", "app.css"), "body{}")

  Genie.config.base_path = "/proxy/8000"

  try
    @test String(HTTP.get("http://127.0.0.1:$PORT/proxy/8000/css/app.css"; status_exception = false).body) != "body{}"

    Genie.config.base_path_strip = true
    response = HTTP.get("http://127.0.0.1:$PORT/proxy/8000/css/app.css")
    @test response.status == 200
    @test String(response.body) == "body{}"
  finally
    Genie.config.base_path = ""
    Genie.config.base_path_strip = false
    Genie.config.server_document_root = document_root
  end
end

@testitem "strip_base_path! rewrites the request target" setup=[GenieTestSetup] begin
  target(t, base_path) = Genie.Server.strip_base_path!(HTTP.Request("GET", t); base_path).target

  @test target("/a/b/c", "/a/b") == "/c"
  @test target("/a/b/c?x=/a/b", "/a/b") == "/c?x=/a/b"
  @test target("/a/b", "/a/b") == "/"
  @test target("/a/b/", "/a/b") == "/"
  @test target("/a/b?x=1", "/a/b") == "/?x=1"
  @test target("/a/bc", "/a/b") == "/a/bc"
  @test target("/c/a/b", "/a/b") == "/c/a/b"
  @test target("/a/b/c", "a/b/") == "/c"
  @test target("/a/b/c", "") == "/a/b/c"
  @test target("/a/b/c", "/") == "/a/b/c"
end


@testitem "BASEPATH_STRIP environment variable sets base_path_strip" setup=[GenieTestSetup] begin
  saved = get(ENV, "BASEPATH_STRIP", nothing)

  try
    for (value, expected) in (("true", true), ("1", true), (" Yes ", true), ("on", true),
                              ("false", false), ("0", false), ("no", false), ("off", false), ("nonsense", false))
      Genie.config.base_path_strip = ! expected
      ENV["BASEPATH_STRIP"] = value
      Genie.Loader.importenv()
      @test Genie.config.base_path_strip == expected
    end

    # an empty value leaves the setting untouched
    Genie.config.base_path_strip = true
    ENV["BASEPATH_STRIP"] = ""
    Genie.Loader.importenv()
    @test Genie.config.base_path_strip == true

    # without the variable the setting is untouched too
    delete!(ENV, "BASEPATH_STRIP")
    Genie.config.base_path_strip = true
    Genie.Loader.importenv()
    @test Genie.config.base_path_strip == true
  finally
    Genie.config.base_path_strip = false
    isnothing(saved) ? delete!(ENV, "BASEPATH_STRIP") : (ENV["BASEPATH_STRIP"] = saved)
  end
end
