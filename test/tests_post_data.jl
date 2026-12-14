@testitem "POST form payload" setup=[GenieTestSetup] begin
  using Genie.Router, Genie.Requests

  route("/") do
    "GET"
  end

  route("/", method = POST) do
    params(:greeting)
  end

  route("/data", method = POST) do
    fields = postpayload(Symbol("fields[]"))
    fields[1] * fields[2] * postpayload(:single)
  end

  sleep(0)
  start_unique_server()

  response = HTTP.request("POST", "http://localhost:$PORT/", ["Content-Type" => "application/x-www-form-urlencoded"], "greeting=Hello")
  @test response.status == 200
  @test String(response.body) == "Hello"

  response = HTTP.request("POST", "http://localhost:$PORT/", ["Content-Type" => "application/x-www-form-urlencoded"], "greeting=Hey you there")
  @test response.status == 200
  @test String(response.body) == "Hey you there"

  response = HTTP.request("GET", "http://localhost:$PORT/", ["Content-Type" => "application/x-www-form-urlencoded"], "greeting=Hello")
  @test response.status == 200
  @test String(response.body) == "GET"

  response = HTTP.request("POST", "http://localhost:$PORT/data", ["Content-Type" => "application/x-www-form-urlencoded"], "fields%5B%5D=Hey you there&fields%5B%5D=&single=")
  @test response.status == 200
  @test String(response.body) == "Hey you there"

  response = HTTP.request("POST", "http://localhost:$PORT/data", ["Content-Type" => "application/x-www-form-urlencoded"], "fields%5B%5D=1&fields%5B%5D=2&single=3")
  @test response.status == 200
  @test String(response.body) == "123"

  response = HTTP.post("http://localhost:$PORT", [], HTTP.Form(Dict("greeting" => "Hello")))
  @test response.status == 200
  @test String(response.body) == "Hello"

  response = HTTP.post("http://localhost:$PORT", [], HTTP.Form(Dict("greeting" => "Hey you there")))
  @test response.status == 200
  @test String(response.body) == "Hey you there"
end

@testitem "POST multipart payload with boundary-like values" begin
  using Genie, HTTP

  boundary = "---------------------------165835533341871402843164108265"

  function multipart_post(value)
    body = "--$boundary\r\nContent-Disposition: form-data; name=\"name\"\r\n\r\n$value\r\n" *
            "--$boundary\r\nContent-Disposition: form-data; name=\"other\"\r\n\r\nlast\r\n--$boundary--\r\n"
    request = HTTP.Request("POST", "/", ["Content-Type" => "multipart/form-data; boundary=$boundary"], Vector{UInt8}(body))

    Genie.Input.post(request)
  end

  for value in ["--\nd", "--", "a\r\n--b", "\r\n--$(boundary[1:10])", "plain"]
    payload = multipart_post(value)

    @test payload["name"] == value
    @test payload["other"] == "last"
  end
end
