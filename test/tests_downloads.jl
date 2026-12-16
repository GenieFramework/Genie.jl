@testitem "File downloads" setup=[GenieTestSetup] begin
  using Genie, HTTP

  dir = mktempdir()
  write(joinpath(dir, "notes.txt"), "Hello from Genie")
  write(joinpath(dir, "raw.bin"), UInt8[0x00, 0xff, 0x80])

  outside = mktempdir()
  write(joinpath(outside, "secret.txt"), "not for download")

  route("/download/notes") do
    Genie.Router.download("notes.txt", root = dir)
  end

  route("/download/raw") do
    Genie.Router.download("raw.bin", root = dir)
  end

  route("/download/missing") do
    Genie.Router.download("missing.txt", root = dir)
  end

  route("/download/outside") do
    Genie.Router.download(joinpath("..", basename(outside), "secret.txt"), root = dir)
  end

  route("/download/csv") do
    Genie.Router.download(Vector{UInt8}("x,y\n1,2\n"), "data.csv", "text/csv")
  end

  get(path) = HTTP.get("http://localhost:$PORT$path"; status_exception = false)

  @testset "text file on disk is sent as an attachment" begin
    response = get("/download/notes")

    @test response.status == 200
    @test HTTP.header(response, "Content-Type") == "text/plain"
    @test HTTP.header(response, "Content-Disposition") == "attachment; filename=notes.txt"
    @test String(response.body) == "Hello from Genie"
  end

  @testset "binary file on disk is sent unchanged" begin
    response = get("/download/raw")

    @test response.status == 200
    @test HTTP.header(response, "Content-Type") == "application/octet-stream"
    @test HTTP.header(response, "Content-Disposition") == "attachment; filename=raw.bin"
    @test response.body == UInt8[0x00, 0xff, 0x80]
  end

  @testset "missing file" begin
    response = get("/download/missing")

    @test response.status == 404
    @test !HTTP.hasheader(response, "Content-Disposition")
  end

  @testset "file outside of root is not sent" begin
    response = get("/download/outside")

    @test response.status in (401, 403)
    @test !occursin("not for download", String(response.body))
  end

  @testset "generated data is sent as an attachment" begin
    response = get("/download/csv")

    @test response.status == 200
    @test HTTP.header(response, "Content-Type") == "text/csv"
    @test HTTP.header(response, "Content-Disposition") == "attachment; filename=data.csv"
    @test String(response.body) == "x,y\n1,2\n"
  end
end
