@testitem "Exported names resolve unambiguously" begin

  using Genie

  function submodules(m::Module, seen = Module[])
    m in seen && return seen
    push!(seen, m)

    for n in names(m; all = true)
      isdefined(m, n) || continue
      v = getfield(m, n)
      v isa Module && parentmodule(v) === m && submodules(v, seen)
    end

    seen
  end

  for m in submodules(Genie)
    @test filter(n -> !isdefined(m, n), names(m)) == Symbol[]
  end

  @test Genie.download === Base.download
  @test Genie.Renderer.Html.Headers === Genie.Headers

  @test Core.eval(Module(), quote
    using Genie
    download
  end) === Base.download

end
