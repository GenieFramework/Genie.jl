@testitem "Skipping DB support at the prompt asks only once" setup=[GenieTestSetup] begin
  using Pkg

  # Pkg.develop clones into the shared dev directory; use a private one so that test items
  # running in parallel don't clone into the same folder at the same time
  olddevdir = get(ENV, "JULIA_PKG_DEVDIR", nothing)
  ENV["JULIA_PKG_DEVDIR"] = mktempdir()

  testdir = pwd()
  project = Base.active_project()
  workdir = Base.Filesystem.mktempdir()
  cd(workdir)

  answers = joinpath(workdir, "answers.txt")
  write(answers, "4\n4\n4\n")

  unread = open(answers) do io
    redirect_stdin(io) do
      Genie.Generator.newapp_mvc("SkipDb", autostart = false, testmode = true)
    end
    readlines(io)
  end

  @test unread == ["4", "4"]
  @test ! isfile(joinpath(workdir, "SkipDb", Genie.config.path_initializers, Genie.SEARCHLIGHT_INITIALIZER_FILE_NAME))

  cd(testdir)
  Pkg.activate(project)

  isnothing(olddevdir) ? delete!(ENV, "JULIA_PKG_DEVDIR") : (ENV["JULIA_PKG_DEVDIR"] = olddevdir)
end
