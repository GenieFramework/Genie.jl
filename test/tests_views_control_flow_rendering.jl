# @testitem "Control flow rendering" setup=[GenieTestSetup] begin
  # @testitem "IF conditional rendering" setup=[GenieTestSetup] begin
    @testitem "IF true" setup=[GenieTestSetup] begin
      using Genie.Renderer.Html
      import Genie.Util: fws

      view = raw"""
                <section class='block'>
                  <% if true; [ %>
                    <h1>Hello</h1>
                    <p>Welcome</p>
                  <% ]end %>
                </section>"""

      @test String(html(view).body) |> fws ==
            """<!DOCTYPE html><html><body><section class="block"><h1>Hello</h1><p>Welcome</p></section></body></html>""" |> fws
    end;

    @testitem "IF false" setup=[GenieTestSetup] begin
      using Genie.Renderer.Html
      import Genie.Util: fws

      view = raw"""
                <section class='block'>
                  <% if false; [ %>
                    <h1>Hello</h1>
                    <p>Welcome</p>
                  <% ]end %>
                </section>"""

      @test String(html(view).body) |> fws ==
            """<!DOCTYPE html><html><body><section class="block"></section></body></html>""" |> fws
    end;

    @testitem "view starting with a for_each block" setup=[GenieTestSetup] begin
      using Genie.Renderer.Html
      import Genie.Util: fws

      view = raw"""
<% for_each(["a", "b"]) do letter %>
<p>$(letter)</p>
<% end %>"""

      @test String(html(view).body) |> fws ==
            "<!DOCTYPE html><html><body><p>a</p><p>b</p></body></html>" |> fws

      @test String(html(view, layout = "<main><% @yield %></main>").body) |> fws ==
            "<!DOCTYPE html><html><body><main><p>a</p><p>b</p></main></body></html>" |> fws
    end;

    @testitem "view starting with a comment and an IF block" setup=[GenieTestSetup] begin
      using Genie.Renderer.Html
      import Genie.Util: fws

      view = raw"""
<!-- greeting -->
<% if true; [ %>
<h1>Hello</h1>
<% ]end %>"""

      @test String(html(view).body) |> fws ==
            "<!DOCTYPE html><html><body><!-- greeting --><h1>Hello</h1></body></html>" |> fws
    end;

    @testitem "embedded code in the head of a full document stays in the head" setup=[GenieTestSetup] begin
      using Genie.Renderer.Html
      import Genie.Util: fws

      view = raw"""<% "" %><html><head><% title("Books") %></head><body><p>list</p></body></html>"""

      @test String(html(view).body) |> fws ==
            "<!DOCTYPE html><html><head><title>Books</title></head><body><p>list</p></body></html>" |> fws
    end;
  # end;
# end;