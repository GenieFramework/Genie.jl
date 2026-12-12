@testitem "Route param with a pattern matching several URI segments" setup=[GenieTestSetup] begin
  using Genie, Genie.Router

  route("/wildcard-photos/:other#.+", named = :wildcard_photos) do
    "other = $(params(:other))"
  end

  body(path) = String(HTTP.request("GET", "http://127.0.0.1:$PORT$path").body)
  status(path) = HTTP.request("GET", "http://127.0.0.1:$PORT$path"; status_exception = false).status

  try
    @test body("/wildcard-photos/12") == "other = 12"
    @test body("/wildcard-photos/long/path/to/12") == "other = long/path/to/12"
    @test body("/wildcard-photos/long/path/to/12?size=xl") == "other = long/path/to/12"
    @test body("/wildcard-photos/a%20b/c") == "other = a b/c"
    @test status("/wildcard-photos") == 404
    @test status("/wildcard-photos/") == 404

    @test body(linkto(:wildcard_photos, other = "long/path")) == "other = long/path"
  finally
    Router.delete!(:wildcard_photos)
  end
end

@testitem "Wildcard route param followed by other segments" setup=[GenieTestSetup] begin
  using Genie, Genie.Router

  route("/wildcard-books/:section#.+/:title", named = :wildcard_books) do
    "section = $(params(:section)), title = $(params(:title))"
  end

  body(path) = String(HTTP.request("GET", "http://127.0.0.1:$PORT$path").body)
  status(path) = HTTP.request("GET", "http://127.0.0.1:$PORT$path"; status_exception = false).status

  try
    @test body("/wildcard-books/fiction/moby-dick") == "section = fiction, title = moby-dick"
    @test body("/wildcard-books/fiction/classics/moby-dick") == "section = fiction/classics, title = moby-dick"
    @test status("/wildcard-books/moby-dick") == 404
  finally
    Router.delete!(:wildcard_books)
  end
end

@testitem "Several wildcard route params in one route" setup=[GenieTestSetup] begin
  using Genie, Genie.Router

  route("/wildcard-multi/:version#.+/resources/:name#.+", named = :wildcard_multi) do
    "version = $(params(:version)), name = $(params(:name))"
  end

  body(path) = String(HTTP.request("GET", "http://127.0.0.1:$PORT$path").body)
  status(path) = HTTP.request("GET", "http://127.0.0.1:$PORT$path"; status_exception = false).status

  try
    @test body("/wildcard-multi/v2/resources/users") == "version = v2, name = users"
    @test body("/wildcard-multi/api/v2/resources/users/42") == "version = api/v2, name = users/42"
    @test body("/wildcard-multi/a/resources/b/resources/c") == "version = a/resources/b, name = c"
    @test status("/wildcard-multi/v2/resources") == 404
  finally
    Router.delete!(:wildcard_multi)
  end
end
