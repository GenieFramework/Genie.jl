# @testitem "JS rendering" setup=[GenieTestSetup] begin
  # @testitem "JSON rendering" setup=[GenieTestSetup] begin
    @testitem "JSON view rendering with vars" setup=[GenieTestSetup] begin
      using Genie, Genie.Renderer, Genie.Renderer.Json

      jsonview = raw"
      Dict(vars(:root) => Dict(lang => greet for (lang,greet) in vars(:greetings)))
      "

      viewfile = mktemp()
      write(viewfile[2], jsonview)
      close(viewfile[2])

      words = Dict(:en => "Hello", :es => "Hola", :pt => "Ola", :it => "Ciao")

      r = json(Genie.Renderer.Path(viewfile[1]), root = "greetings", greetings = words)

      json_str = String(r.body)
      @test json_str == """{"greetings":{"en":"Hello","it":"Ciao","pt":"Ola","es":"Hola"}}""" ||
            json_str == """{"greetings":{"en":"Hello","es":"Hola","it":"Ciao","pt":"Ola"}}"""

      Genie.Renderer.clear_task_storage()
    end;

    @testitem "JSON struct rendering" setup=[GenieTestSetup] begin
      struct Person
        name::String
        age::Int
      end

      p = Person("John Doe", 42)

      using Genie.Renderers.Json

      @test String(json(p).body) == """{"name":"John Doe","age":42}"""
    end

    @testitem "JSON rendering keeps array dimensions" setup=[GenieTestSetup] begin
      using Genie.Renderers.Json

      m = [1 2 3; 4 5 6]

      @test String(json(m).body) == "[[1,4],[2,5],[3,6]]"
      @test String(json(collect(eachrow(m))).body) == "[[1,2,3],[4,5,6]]"
      @test String(json(zeros(Float64, 2, 2)).body) == "[[0.0,0.0],[0.0,0.0]]"
      @test String(json(Dict("m" => m)).body) == """{"m":[[1,4],[2,5],[3,6]]}"""
      @test String(json(reshape(1:8, 2, 2, 2)).body) == "[[[1,2],[3,4]],[[5,6],[7,8]]]"
    end

    @testitem "Pre-serialized JSON string response" setup=[GenieTestSetup] begin
      using Genie.Renderer

      flat = "[1,4,2,5,3,6]"
      r = Genie.Renderer.respond(flat, :json)

      @test String(r.body) == flat
      @test HTTP.header(r, "Content-Type") == "application/json; charset=utf-8"
    end
  # end;
# end;