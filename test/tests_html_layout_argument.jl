@testitem "html layout argument for string views" setup=[GenieTestSetup] begin
  using Genie, Genie.Renderer, Genie.Renderer.Html
  using Markdown
  import Genie.Util: fws

  expected = "<!DOCTYPE html><html><body><div id=\"named\"><h1>Welcome</h1></div></body></html>" |> fws
  path_app = Genie.config.path_app

  mktempdir() do dir
    layoutfile = joinpath(mkpath(joinpath(dir, "layouts")), "named.jl.html")
    write(layoutfile, "<div id=\"named\"><% @yield %></div>")

    try
      Genie.config.path_app = dir

      @test Html.html("<h1>Welcome</h1>", layout = :named).body |> String |> fws == expected
      @test Html.html(md"# Welcome", layout = :named).body |> String |> fws == expected
      @test_throws ErrorException Html.html("<h1>Welcome</h1>", layout = :missing)
    finally
      Genie.config.path_app = path_app
    end

    @test Html.html("<h1>Welcome</h1>", layout = Renderer.filepath(layoutfile)).body |> String |> fws == expected
    @test Html.html("<h1>Welcome</h1>", layout = read(layoutfile, String)).body |> String |> fws == expected
    @test Html.html("<h1>Welcome</h1>", layout = () -> read(layoutfile, String)).body |> String |> fws == expected
  end
end
