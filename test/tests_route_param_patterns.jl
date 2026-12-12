@testitem "Route param pattern applies only to its own param" setup=[GenieTestSetup] begin
  using Genie, Genie.Router

  default_match = match(r"^/\(\?P<name>(.+)\)$", Router.parse_route("/:name")[1])[1]

  @test Router.parse_route("/u/:id#[0-9]+/:name")[1] == "/u/(?P<id>[0-9]+)/(?P<name>$default_match)"
  @test Router.parse_route("/u/:name/:id#[0-9]+")[1] == "/u/(?P<name>$default_match)/(?P<id>[0-9]+)"
  @test Router.parse_route("/u/:id::Int#[0-9]+/:name") ==
        ("/u/(?P<id>[0-9]+)/(?P<name>$default_match)", ["id", "name"], Any[Int, Any])
  @test Router.parse_route("/u/:a#[0-9]+/x/:b/:c#[a-z]+/:d")[1] ==
        "/u/(?P<a>[0-9]+)/x/(?P<b>$default_match)/(?P<c>[a-z]+)/(?P<d>$default_match)"

  route("/pattern-first/:id#[0-9]+/:name", named = :pattern_first) do
    "id = $(params(:id)), name = $(params(:name))"
  end

  route("/pattern-last/:name/:id#[0-9]+", named = :pattern_last) do
    "name = $(params(:name)), id = $(params(:id))"
  end

  route("/pattern-typed/:id::Int#[0-9]+/:name", named = :pattern_typed) do
    "id = $(params(:id) + 1), name = $(params(:name))"
  end

  body(path) = String(HTTP.request("GET", "http://127.0.0.1:$PORT$path").body)
  status(path) = HTTP.request("GET", "http://127.0.0.1:$PORT$path"; status_exception = false).status

  try
    @test body("/pattern-first/1/bob") == "id = 1, name = bob"
    @test body("/pattern-first/1/2") == "id = 1, name = 2"
    @test status("/pattern-first/x/bob") == 404

    @test body("/pattern-last/bob/1") == "name = bob, id = 1"
    @test status("/pattern-last/bob/x") == 404

    @test body("/pattern-typed/1/bob") == "id = 2, name = bob"
    @test status("/pattern-typed/x/bob") == 404
  finally
    Router.delete!(:pattern_first)
    Router.delete!(:pattern_last)
    Router.delete!(:pattern_typed)
  end
end
