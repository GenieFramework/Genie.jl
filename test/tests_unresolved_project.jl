@testitem "Active project without a resolved manifest" begin
  using Genie, Pkg

  mktempdir() do dir
    write(joinpath(dir, "Project.toml"), """
    [deps]
    TimeZones = "f269a46b-ccf7-5d73-abea-4c690281aa53"
    """)

    active_project = Base.ACTIVE_PROJECT[]
    try
      Base.ACTIVE_PROJECT[] = dir
      @test_throws Pkg.Types.PkgError Pkg.dependencies()

      @test Genie.Util.package_version("Genie.jl") == "main"
      @test Genie.Util.package_version(Genie) == "v$(pkgversion(Genie))"
      @test Genie.Assets.dev_branch(Genie) === nothing
      @test Genie.Assets.AssetsConfig(Genie).version == "v$(pkgversion(Genie))"
      @test Genie.Assets.__init__() === nothing
    finally
      Base.ACTIVE_PROJECT[] = active_project
      Genie.Assets.__init__()
    end
  end
end
