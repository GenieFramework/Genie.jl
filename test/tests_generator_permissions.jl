@testitem "New app files are writable when the templates are read-only" begin
  using Genie

  allfiles(dir) = [joinpath(root, f) for (root, _, files) in walkdir(dir) for f in files]
  readonly(files) = filter(f -> uperm(f) & 0x02 == 0, files)

  templates = joinpath(pkgdir(Genie), Genie.Generator.NEW_APP_PATH)
  modes = Dict(f => filemode(f) for f in allfiles(templates))

  try
    foreach(f -> chmod(f, 0o444), keys(modes))

    cd(mktempdir()) do
      app_path = abspath("MicroApp")
      Genie.Generator.microstack_app("MicroApp", app_path)
      Genie.Generator.mvc_support(app_path)
      Genie.Generator.db_support(app_path, true, false)

      @test !isempty(allfiles(app_path))
      @test isempty(readonly(allfiles(app_path)))
    end

    cd(mktempdir()) do
      app_path = abspath("FullApp")
      Genie.Generator.fullstack_app("FullApp", app_path)

      @test !isempty(allfiles(app_path))
      @test isempty(readonly(allfiles(app_path)))
    end
  finally
    foreach(((f, mode),) -> chmod(f, mode), pairs(modes))
  end
end
