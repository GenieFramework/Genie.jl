@testitem "Generated test runner shows logged errors" setup=[GenieTestSetup] begin
  using Logging

  app_path = mktempdir()
  mkpath(joinpath(app_path, Genie.config.path_src))
  Genie.Generator.write_app_custom_files("my_app", app_path)

  runner = read(joinpath(app_path, "test", "runtests.jl"), String)
  logger_setup = filter(contains("global_logger"), split(runner, '\n'))
  @test length(logger_setup) == 1

  previous_logger = global_logger()
  try
    Core.eval(Main, :(using Logging))
    Core.eval(Main, Meta.parse(only(logger_setup)))
    @test Logging.min_enabled_level(global_logger()) <= Logging.Error
  finally
    global_logger(previous_logger)
  end
end
