# @testitem "Fullstack app" setup=[GenieTestSetup] begin

  @testitem "Create and run a full stack app with resources" setup=[GenieTestSetup] begin
    using Logging
    Logging.global_logger(NullLogger())

    testdir = pwd()
    using Pkg

    # Pkg.develop clones into the shared dev directory; use a private one so that test items
    # running in parallel don't clone into the same folder at the same time
    olddevdir = get(ENV, "JULIA_PKG_DEVDIR", nothing)
    ENV["JULIA_PKG_DEVDIR"] = mktempdir()
    content = "Test OK!"

    workdir = Base.Filesystem.mktempdir()
    cd(workdir)

    Genie.Generator.newapp("fullstack_test", fullstack = true, testmode = true, interactive = false, autostart = false)

    Genie.Generator.newcontroller("Foo", pluralize = false)
    @test isfile(joinpath("app", "resources", "foo", "FooController.jl")) == true

    mkpath(joinpath("app", "resources", "foo", "views"))
    @test isdir(joinpath("app", "resources", "foo", "views")) == true

    open(joinpath("app", "resources", "foo", "views", "foo.jl.html"), "w") do io
      write(io, content)
    end
    @test isfile(joinpath("app", "resources", "foo", "views", "foo.jl.html")) == true

    route("/test") do
      Genie.Renderer.Html.html(:foo, :foo)
    end

    up(9999)
    sleep(10)

    r = Genie.Requests.HTTP.request("GET", "http://localhost:9999/test")

    @test occursin(content, String(r.body)) == true

    cd(testdir)
    Pkg.activate(".")

    isnothing(olddevdir) ? delete!(ENV, "JULIA_PKG_DEVDIR") : (ENV["JULIA_PKG_DEVDIR"] = olddevdir)
  end;

# end;