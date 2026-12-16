@testitem "Unix bin scripts keep LF line endings in a Windows checkout" begin
  using Genie

  git(dir, args...) = run(pipeline(`git -C $dir -c user.name=genie -c user.email=genie@example.com $args`, stdout = devnull, stderr = devnull))
  scripts = ["repl", "server", "runtask"]

  mktempdir() do dir
    app = joinpath(dir, "app")
    checkout = joinpath(dir, "checkout")
    mkpath(app)

    cp(joinpath(pkgdir(Genie), Genie.Generator.NEW_APP_PATH, ".gitattributes"), joinpath(app, ".gitattributes"))
    Genie.Generator.setup_nix_bin_files(app)

    git(app, "init")
    git(app, "add", "-A")
    git(app, "commit", "-m", "init")
    git(dir, "-c", "core.autocrlf=true", "clone", app, checkout)

    for script in scripts
      @test !occursin('\r', read(joinpath(checkout, "bin", script), String))
    end
  end
end
