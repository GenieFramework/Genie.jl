@testitem "Payload of requests without a payload method" setup=[GenieTestSetup] begin

  using Genie, HTTP
  using Genie.Requests

  describe() = string(rawpayload(), "|", jsonpayload(), "|", postpayload(:q, ""), "|", get(params(), :u, ""))

  route("/payload/search", describe)
  route("/payload/search", describe, method = DELETE)

  url = "http://localhost:$PORT/payload/search?u=1"

  for method in ("GET", "DELETE")
    response = HTTP.request(method, url, ["Content-Type" => "application/json"], """{"q":"julia"}""")
    @test response.status == 200
    @test String(response.body) == """{"q":"julia"}|Dict{String, Any}("q" => "julia")||1"""

    response = HTTP.request(method, url, ["Content-Type" => "text/plain"], "julia")
    @test response.status == 200
    @test String(response.body) == "julia|nothing||1"

    response = HTTP.request(method, url, ["Content-Type" => "application/x-www-form-urlencoded"], "q=julia")
    @test response.status == 200
    @test endswith(String(response.body), "|nothing|julia|1")

    response = HTTP.request(method, url)
    @test response.status == 200
    @test String(response.body) == "|nothing||1"
  end
end
