@testitem "Generated apps install the running Genie's major version" setup=[GenieTestSetup] begin
  using Pkg

  spec = Genie.Generator.genie_pkgspec()

  @test spec.name == "Genie"
  @test pkgversion(Genie) in Pkg.Types.VersionSpec(spec.version)
end
