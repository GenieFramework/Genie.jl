# @testitem "Advanced rendering" setup=[GenieTestSetup] begin

  @testitem "for_each renders local variables" setup=[GenieTestSetup] begin
    using Genie.Renderer.Html
    import Genie.Util: fws

    view = raw"""
<ol>
<% for_each(["a", "b", "c"]) do letter %>
<li>$(letter)</li>
<% end %>
</ol>"""

    r = html(view)

    @test String(r.body) |> fws ==
          "<!DOCTYPE html><html><body><ol><li>a</li><li>b</li><li>c</li></ol></body></html>" |> fws
  end;

  # TODO: this test doesn't seem to check the right things - and most likely was passing by accident
  # disabled for now -- to review

#   @testitem "for_each can not access module variables" setup=[GenieTestSetup] begin
#     using Genie.Renderer.Html

#     x = 100

#     view = raw"""
# <ol>
# <% for_each(["a", "b", "c"]) do letter %>
# <li>$(letter) = $x</li>
# <% end %>
# </ol>"""

#     @test_throws UndefVarError html(view)
#   end;

  @testitem "for_each can access view variables" setup=[GenieTestSetup] begin
    using Genie.Renderer.Html
    import Genie.Util: fws

    view = raw"""
<ol>
<% for_each(["a", "b", "c"]) do letter %>
<li>$(letter) = $(vars(:x))</li>
<% end %>
</ol>"""

    r = html(view, x = 100)

    @test String(r.body) |> fws ==
          "<!DOCTYPE html><html><body><ol><li>a = 100</li><li>b = 100</li><li>c = 100</li></ol></body></html>" |> fws
  end;

  @testitem "for_each can access context variables" setup=[GenieTestSetup] begin
    using Genie.Renderer.Html
    import Genie.Util: fws

    view = raw"""
<ol>
<% for_each(["a", "b", "c"]) do letter %>
<li>$(letter) = $x</li>
<% end %>
</ol>"""

    r = html(view, context = @__MODULE__, x = 200)

    @test String(r.body) |> fws ==
          "<!DOCTYPE html><html><body><ol><li>a = 200</li><li>b = 200</li><li>c = 200</li></ol></body></html>" |> fws
  end;

  @testitem "for_each renders every node of its body" setup=[GenieTestSetup] begin
    using Genie.Renderer.Html
    import Genie.Util: fws

    view = raw"""
<ol>
<% for_each(["a", "b"]) do letter %>
<li>$(letter)</li>
<li>$(uppercase(letter))</li>
<% end %>
</ol>"""

    r = html(view)

    @test String(r.body) |> fws ==
          "<!DOCTYPE html><html><body><ol><li>a</li><li>A</li><li>b</li><li>B</li></ol></body></html>" |> fws
  end;

  @testitem "nested for_each renders the outer loops" setup=[GenieTestSetup] begin
    using Genie.Renderer.Html
    import Genie.Util: fws

    view = raw"""
<div>
<% for_each(vars(:hierarchy)) do (unit, surveys) %>
<h1>$(unit)</h1>
<% for_each(surveys) do (survey, questions) %>
<h2>$(survey)</h2>
<% for_each(questions) do question %>
<p>$(question)</p>
<% end %>
<% end %>
<footer>$(unit)</footer>
<% end %>
</div>"""

    r = html(view, hierarchy = ["u1" => ["s1" => ["q1", "q2"], "s2" => ["q3"]], "u2" => ["s3" => String[]]])

    @test String(r.body) |> fws ==
          string("<!DOCTYPE html><html><body><div>",
                  "<h1>u1</h1><h2>s1</h2><p>q1</p><p>q2</p><h2>s2</h2><p>q3</p><footer>u1</footer>",
                  "<h1>u2</h1><h2>s3</h2><footer>u2</footer>",
                  "</div></body></html>") |> fws
  end;

  @testitem "for_each renders the value of a trailing expression" setup=[GenieTestSetup] begin
    using Genie.Renderer.Html
    import Genie.Util: fws

    view = raw"""
<ol>
<% for_each([1, 2]) do number %>
<% double = number * 2 %>
<% if isodd(number) %>
<li>odd</li>
<% else %>
<li>even</li>
<% end %>
<% double %>
<% end %>
</ol>"""

    r = html(view)

    @test String(r.body) |> fws ==
          "<!DOCTYPE html><html><body><ol><li>odd</li>2<li>even</li>4</ol></body></html>" |> fws
  end;

  @testitem "non registered tags are rendered" setup=[GenieTestSetup] begin
    using Genie.Renderer.Html
    import Genie.Util: fws

    view = raw"""
      <div>
        <custom-tag>
          <p>hello $name</p>
        </custom-tag>
      </div>
    """

    r = html(view, name = "Adrian")

    @test String(r.body) |> fws ==
          "<!DOCTYPE html><html><body><div><custom-tag><p>hello Adrian</p></custom-tag></div></body></html>" |> fws
  end;
# end;