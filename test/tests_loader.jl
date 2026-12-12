@testitem "Sort Load Order based on .autoload" setup=[GenieTestSetup] begin
    order = Genie.Loader.sort_load_order("loader", readdir("loader"))
    @test order == ["xyz.jl", "-my-test-file.jl", "def.jl", "Abc.jl", ".autoload", "Aaa.jl", "Abb.jl"]

    @test get(ENV, "FOO", "") == ""
    Genie.Loader.load_dotenv()
    @test get(ENV, "FOO", "") == "bar"
    delete!(ENV, "FOO")
end

@testitem "Loading of submodules via @using" setup=[GenieTestSetup] begin
    # @test_logs (:info, "loading MyModule") include(joinpath(@__DIR__, "loader_using/include-mymodule-1.jl"))
    # somehow the above test doesn't capture the output, so we're just testing the success

    # loading from the Main module via `using`
    @test (include(joinpath(@__DIR__, "loader_using/using_from_main.jl")); true)
    # loading from a module with a relative path
    @test (include(joinpath(@__DIR__, "loader_using/using_from_submodule_relative.jl")); true)
    # loading from a module with a path relative to project directory
    @test (include(joinpath(@__DIR__, "loader_using/using_from_submodule_project.jl")); true)
end

@testitem "loadapp loads app.jl from the given path" setup=[GenieTestSetup] begin
    apppath = joinpath(@__DIR__, "loader_apppath")
    context = Module(:LoadAppPathTest)
    startdir = pwd()
    appenv = Genie.config.app_env

    try
        mktempdir() do elsewhere
            cd(elsewhere)
            withenv("GENIE_ENV" => "test", "GENIE_BANNER" => "false") do
                Genie.loadapp(apppath; context)
            end
        end

        @test isdefined(context, :LOADED_FROM)
        @test realpath(Base.invokelatest(getproperty, context, :LOADED_FROM)) == realpath(apppath)
    finally
        cd(startdir)
        Genie.config.app_env = appenv
    end
end
