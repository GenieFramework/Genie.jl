@testitem "Error pages rendered in a layout" setup=[GenieTestSetup] begin
  using Genie.Router

  testdir = pwd()
  appdir = mktempdir()
  cd(appdir)

  mkpath(joinpath(Genie.config.path_app, "layouts"))
  write(joinpath(Genie.config.path_app, "layouts", "legal.jl.html"), raw"""<main><% @yield %></main><footer>LEGAL LINKS</footer>""")

  views = joinpath(Genie.config.path_resources, "errors", "views")
  mkpath(views)
  write(joinpath(views, "error_404.jl.html"), raw"""<h1>Nothing here: $(vars(:error_message)) ($(vars(:error_code)))</h1>""")
  write(joinpath(views, "error_500.jl.html"), raw"""<h1>Oops</h1><pre>$(vars(:error_message))|$(vars(:error_info))</pre>""")

  app_env = Genie.config.app_env

  try
    # default: no layout
    @test Genie.config.error_layout === nothing
    response = Genie.Router.error("missing", MIME"text/html", Val(404))
    @test response.status == 404
    @test ! occursin("LEGAL LINKS", String(response.body))

    Genie.config.error_layout = :legal

    # 404 is rendered with its view inside the layout
    response = Genie.Router.error("missing", MIME"text/html", Val(404))
    body = String(response.body)
    @test response.status == 404
    @test occursin("LEGAL LINKS", body)
    @test occursin("Nothing here: missing (404)", body)

    # the layout can be given as a string too
    Genie.config.error_layout = "legal"
    @test occursin("LEGAL LINKS", String(Genie.Router.error("missing", MIME"text/html", Val(404)).body))
    Genie.config.error_layout = :legal

    # 500: the message and info are only passed in development
    Genie.config.app_env = "dev"
    body = String(Genie.Router.error("secret stacktrace", MIME"text/html", Val(500); error_info = "secret info").body)
    @test occursin("Oops", body) && occursin("secret stacktrace", body) && occursin("secret info", body)

    Genie.config.app_env = "prod"
    response = Genie.Router.error("secret stacktrace", MIME"text/html", Val(500); error_info = "secret info")
    body = String(response.body)
    @test response.status == 500
    @test occursin("LEGAL LINKS", body) && occursin("Oops", body)
    @test ! occursin("secret stacktrace", body) && ! occursin("secret info", body)

    # no view for the error code: falls back to the default error page and keeps the status
    response = Genie.Router.error(401, "no access", MIME"text/html")
    @test response.status == 401
    @test ! occursin("LEGAL LINKS", String(response.body))

    # missing layout: falls back to the default error page
    Genie.config.error_layout = :does_not_exist
    response = Genie.Router.error("missing", MIME"text/html", Val(404))
    @test response.status == 404
    @test ! occursin("Nothing here", String(response.body))
  finally
    Genie.config.error_layout = nothing
    Genie.config.app_env = app_env
    cd(testdir)
  end
end
