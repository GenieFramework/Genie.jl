@testitem "New app with DB support leaves the caller's project untouched" setup=[GenieTestSetup] begin
  using Pkg

  testdir = pwd()
  project = Base.active_project()
  workdir = Base.Filesystem.mktempdir()
  caller = joinpath(workdir, "caller")
  mkpath(caller)
  cd(workdir)

  try
    Pkg.activate(caller)

    Genie.Generator.newapp("DbApp", dbsupport = true, autostart = false, interactive = false)

    @test ! isfile(joinpath(caller, "Project.toml"))

    app_project = Pkg.TOML.parsefile(joinpath(workdir, "DbApp", "Project.toml"))
    @test app_project["name"] == "DbApp"
    @test haskey(app_project, "uuid")
    @test haskey(app_project["deps"], "SearchLight")
    @test ! isfile(joinpath(workdir, "DbApp", "Project_sample.toml"))
  finally
    cd(testdir)
    Pkg.activate(project)
  end
end
