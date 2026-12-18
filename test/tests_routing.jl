# @testitem "Routing edge cases" setup=[GenieTestSetup] begin

  @testitem "Emoji routing" setup=[GenieTestSetup] begin
    route("/✔/🧞/♥/❤") do
      "/✔/🧞/♥/❤"
    end

    response = try
      HTTP.request("GET", "http://127.0.0.1:$PORT/✔/🧞/♥/❤")
    catch ex
      ex.response
    end

    @test response.status == 200
    @test String(response.body) == "/✔/🧞/♥/❤"

    # don't leave a catch-all route behind for the test items sharing this process
    Genie.Router.delete!(:emoji_routing_with_params)
  end;

  @testitem "Emoji routing ✔" setup=[GenieTestSetup] begin
    route("/✔") do
      "All good"
    end

    response = try
      HTTP.request("GET", "http://127.0.0.1:$PORT/✔")
    catch ex
      ex.response
    end

    @test response.status == 200
    @test String(response.body) == "All good"
  end;

  @testitem "Encoded urls é" setup=[GenieTestSetup] begin
    route("/réception") do
      "Meet at réception"
    end

    response = try
      HTTP.request("GET", "http://127.0.0.1:$PORT/réception")
    catch ex
      ex.response
    end

    @test response.status == 200
    @test String(response.body) == "Meet at réception"
  end;

  @testitem "Emoji routing with params" setup=[GenieTestSetup] begin
    using Genie, Genie.Requests
    route("/:check/:genie/:smallheart/:bigheart", named = :emoji_routing_with_params) do
      "/$(payload(:check))/$(payload(:genie))/$(payload(:smallheart))/$(payload(:bigheart))"
    end

    response = try
      HTTP.request("GET", "http://127.0.0.1:$PORT/✔/🧞/♥/❤")
    catch ex
      ex.response
    end

    @test response.status == 200
    @test String(response.body) == "/✔/🧞/♥/❤"
  end;

  @testitem "Exact routes take priority over routes with params" setup=[GenieTestSetup] begin
    using Genie, Genie.Router

    route("/projects/new", named = :exact_projects_new) do
      "new project"
    end

    route("/projects/:id", named = :exact_projects_id) do
      "project $(params(:id))"
    end

    # the order of the other routes is unchanged: the newest matching route wins
    route("/overlap/:a", named = :exact_overlap_a) do
      "a $(params(:a))"
    end

    route("/overlap/:b", named = :exact_overlap_b) do
      "b $(params(:b))"
    end

    # only routes of the requested method are considered
    route("/projects/new", method = POST, named = :exact_projects_new_post) do
      "created"
    end

    try
      body(path; method = "GET") = String(HTTP.request(method, "http://127.0.0.1:$PORT$path").body)

      @test body("/projects/new") == "new project"
      @test body("/projects/new/") == "new project"
      @test body("/projects/new?a=b") == "new project"
      @test body("/projects/42") == "project 42"
      @test body("/overlap/1") == "b 1"
      @test body("/projects/new"; method = "POST") == "created"
    finally
      for name in (:exact_projects_new, :exact_projects_id, :exact_overlap_a, :exact_overlap_b, :exact_projects_new_post)
        Genie.Router.delete!(name)
      end
    end
  end;

# end