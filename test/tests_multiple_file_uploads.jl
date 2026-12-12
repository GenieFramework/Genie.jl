@testitem "Multiple file uploads under the same input name" setup=[GenieTestSetup] begin
  using Genie.Router, Genie.Requests

  route("/upload", method = POST) do
    files = multifilespayload(:docs)

    join([
      string(length(files)),
      join(["$(filename(f)):$(read(f, String))" for f in files], ","),
      filename(filespayload(:docs)),
      string(length(filespayload())),
      string(length(multifilespayload(:single))),
      string(length(multifilespayload(:missing))),
      postpayload(:greeting)
    ], "|")
  end

  sleep(0)
  start_unique_server()

  boundary = "----GenieTestBoundary"
  filepart(name, filename, content) = "--$boundary\r\nContent-Disposition: form-data; name=\"$name\"; filename=\"$filename\"\r\nContent-Type: text/plain\r\n\r\n$content\r\n"
  body = filepart("docs", "a.txt", "AAA") *
          filepart("docs", "b.txt", "BBB") *
          filepart("docs", "c.txt", "CCC") *
          filepart("single", "s.txt", "SSS") *
          "--$boundary\r\nContent-Disposition: form-data; name=\"greeting\"\r\n\r\nhello\r\n" *
          "--$boundary--\r\n"

  response = HTTP.request("POST", "http://localhost:$PORT/upload", ["Content-Type" => "multipart/form-data; boundary=$boundary"], body)

  @test response.status == 200
  @test String(response.body) == "3|a.txt:AAA,b.txt:BBB,c.txt:CCC|c.txt|2|1|0|hello"
end
