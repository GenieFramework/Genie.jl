@testitem "Nested query params" setup=[GenieTestSetup] begin
  using Genie.Router, Genie.Requests

  route("/") do
    join([
      params(:draw),
      params(:columns)[0][:data],
      params(:columns)[0][:search][:value],
      params(:columns)[1][:data],
      params(:order)[0][:column],
      params(:search)[:value],
      params(Symbol("columns[0][data]")),
      query(Symbol("columns[1][data]"))
    ], "|")
  end

  route("/flat") do
    string(params(:x), "|", join(params(Symbol("y[]")), ","), "|", haskey(params(), :y))
  end

  route("/reserved") do
    string(haskey(params(:GET), :a), "|", haskey(params(:POST), :a), "|", params(Symbol("POST[a]")))
  end

  sleep(0)
  start_unique_server()

  expected = "1|id|abc|name|asc|xyz|id|name"

  response = HTTP.request("GET", "http://127.0.0.1:$PORT/?draw=1&columns[0][data]=id&columns[0][search][value]=abc&columns[1][data]=name&order[0][column]=asc&search[value]=xyz"; status_exception = false)
  @test response.status == 200
  @test String(response.body) == expected

  response = HTTP.request("GET", "http://127.0.0.1:$PORT/?draw=1&columns%5B0%5D%5Bdata%5D=id&columns%5B0%5D%5Bsearch%5D%5Bvalue%5D=abc&columns%5B1%5D%5Bdata%5D=name&order%5B0%5D%5Bcolumn%5D=asc&search%5Bvalue%5D=xyz"; status_exception = false)
  @test response.status == 200
  @test String(response.body) == expected

  # nested keys next to `name[]` keys
  response = HTTP.request("GET", "http://127.0.0.1:$PORT/?draw=1&tags[]=a&tags[]=b&columns[0][data]=id&columns[0][search][value]=abc&columns[1][data]=name&order[0][column]=asc&search[value]=xyz"; status_exception = false)
  @test response.status == 200
  @test String(response.body) == expected

  # flat and `name[]` params are left untouched
  response = HTTP.request("GET", "http://127.0.0.1:$PORT/flat?x=9&x[a]=1&y[]=1&y[]=2"; status_exception = false)
  @test response.status == 200
  @test String(response.body) == "9|1,2|false"

  response = HTTP.request("GET", "http://127.0.0.1:$PORT/flat?x[a]=1&x=9&y[]=1&y[]=2"; status_exception = false)
  @test response.status == 200
  @test String(response.body) == "9|1,2|false"

  # the request's own collections can not be written to
  response = HTTP.request("GET", "http://127.0.0.1:$PORT/reserved?GET[a]=1&POST[a]=1"; status_exception = false)
  @test response.status == 200
  @test String(response.body) == "false|false|1"
end


@testitem "Nested POST form params" setup=[GenieTestSetup] begin
  using Genie.Router, Genie.Requests

  route("/", method = POST) do
    join([
      params(:draw),
      params(:columns)[0][:data],
      params(:columns)[0][:search][:value],
      params(:columns)[1][:data],
      params(:order)[0][:column],
      params(:search)[:value],
      params(Symbol("columns[0][data]")),
      postpayload(Symbol("columns[1][data]")),
      join(postpayload(Symbol("tags[]")), ",")
    ], "|")
  end

  sleep(0)
  start_unique_server()

  headers = ["Content-Type" => "application/x-www-form-urlencoded"]
  expected = "1|id|abc|name|asc|xyz|id|name|a,b"

  response = HTTP.request("POST", "http://127.0.0.1:$PORT/", headers, "draw=1&tags[]=a&tags[]=b&columns[0][data]=id&columns[0][search][value]=abc&columns[1][data]=name&order[0][column]=asc&search[value]=xyz"; status_exception = false)
  @test response.status == 200
  @test String(response.body) == expected

  response = HTTP.request("POST", "http://127.0.0.1:$PORT/", headers, "draw=1&tags%5B%5D=a&tags%5B%5D=b&columns%5B0%5D%5Bdata%5D=id&columns%5B0%5D%5Bsearch%5D%5Bvalue%5D=abc&columns%5B1%5D%5Bdata%5D=name&order%5B0%5D%5Bcolumn%5D=asc&search%5Bvalue%5D=xyz"; status_exception = false)
  @test response.status == 200
  @test String(response.body) == expected
end
