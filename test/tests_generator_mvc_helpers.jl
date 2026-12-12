@testitem "MVC support adds the validation helper only to apps with DB support" setup=[GenieTestSetup] begin
  helper(app_path) = joinpath(app_path, Genie.config.path_helpers, "ValidationHelper.jl")

  @testset "App without DB support" begin
    app_path = mktempdir()
    Genie.Generator.mvc_support(app_path)

    @test isdir(joinpath(app_path, Genie.config.path_resources))
    @test isdir(joinpath(app_path, Genie.config.path_app, "layouts"))
    @test ! isfile(helper(app_path))
  end

  @testset "App with DB support" begin
    app_path = mktempdir()
    Genie.Generator.db_intializer(app_path)
    Genie.Generator.mvc_support(app_path)

    @test isfile(helper(app_path))
    @test occursin("using Genie, SearchLight", read(helper(app_path), String))
  end
end
