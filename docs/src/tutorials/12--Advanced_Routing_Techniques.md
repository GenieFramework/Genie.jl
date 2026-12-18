# Advanced routing techniques

Genie's router can be considered the brain of the app, matching web requests to handler functions, extracting and
setting up the request's variables and the execution environment, and invoking the response methods.

## Static routing

Starting with the simplest case, we can register "plain" routes by using the `route` method. The method takes as its
required arguments the URI string or pattern -- and the handler function that will be invoked in order to provide the
response. The router supports two ways of registering routes, either `route(pattern::String, f::Function)` or
`route(f::Function, pattern::String)`. The first syntax is for passing function references -- while the second is for
defining inline functions (lambdas).

### Example

The following snippet defines a function `greet` which returns the "Welcome to Genie!" string. We use the function as
our route handler, by passing a reference to it as the second argument to the `route` method.

```julia
using Genie

greet() = "Welcome to Genie!"

route("/greet", greet)          # [GET] /greet => greet

up() # start the server
```

If you use your browser to navigate to <http://127.0.0.1:8000/greet> you'll see the code in action.

However, defining a dedicated handler function might be overkill for simple cases like this. As such, Genie allows
registering in-line handlers:

```julia
route("/bye") do
  "Good bye!"
end                 # [GET] /bye => ()
```

You can just navigate to <http://127.0.0.1:8000/bye> -- the route is instantly available in the app.

---
**HEADS UP**

Exact literal paths are tried first, regardless of registration order. For example, `/projects/new` takes precedence
over `/projects/:id` for a request to `/projects/new`. Leading and trailing slashes are ignored when identifying exact
paths, and the request method must match (a `GET` route can also handle `HEAD`).

Among the remaining matching routes, the newest registered route wins. Dynamic routes are not otherwise ranked by
specificity. A catch-all such as `/*` can therefore override older dynamic routes, but not an exact literal route.

Since Genie 6.5, this precedence also applies when the dynamic route was registered after the literal route. To find
potentially affected same-method routes in an application, run the following after registering its routes:

```julia
using Genie

function shadowed_literals(rs = Genie.Router.routes(reversed = false))
  out = Tuple{String,String,String}[]
  for (i, literal) in enumerate(rs)
    occursin(r"[:*#]", literal.path) && continue
    for pattern in @view rs[i+1:end]
      pattern.method == literal.method || continue
      regex = Regex("^" * Genie.Router.parse_route(pattern.path, context = pattern.context)[1] * "\$")
      occursin(regex, literal.path) && push!(out, (literal.method, literal.path, pattern.path))
    end
  end
  out
end
shadowed_literals()
```

The result contains `(method, literal_path, newer_pattern)` tuples. This is a preliminary check: it does not cover
cross-method `HEAD`/`GET` matching or every possible path normalization and parameter-conversion case.

---

## Dynamic routing (using route parameters)

Static routing works great for fixed URLs. But what if we have dynamic URLs, where the components map to information in
the backend (like database IDs) and vary with each request? For example, how would we handle a URL like
`"/customers/57943/orders/458230"`, where `57943` is the customer id and `458230` is the order id.

Such situations are handled through dynamic routing or route parameters. For the previous example,
`"/customers/57943/orders/458230"`, we can define a dynamic route as `"/customers/:customer_id/orders/:order_id"`.
Upon matching the request, the Router will unpack the values and expose them in the `params` collection.

### Example

```julia
using Genie, Genie.Requests

route("/customers/:customer_id/orders/:order_id") do
  "You asked for the order $(payload(:order_id)) for customer $(payload(:customer_id))"
end

up()
```

## Routing methods (`GET`, `POST`, `PUT`, `PATCH`, `DELETE`, `OPTIONS`)

By default, routes handle `GET` requests, since these are the most common. In order to define routes for handling other
types of request methods, we need to pass the `method` keyword argument, indicating the HTTP method we want to respond to.
Genie's Router supports `GET`, `POST`, `PUT`, `PATCH`, `DELETE`, `OPTIONS` methods.

The router defines and exports constants for each of these as `Router.GET`, `Router.POST`, `Router.PUT`, `Router.PATCH`,
`Router.DELETE`, and `Router.OPTIONS`.

### Example

We can setup the following `PATCH` route:

```julia
using Genie, Genie.Requests

route("/patch_stuff", method = PATCH) do
  "Stuff to patch"
end

up()
```

And we can test it using the `HTTP` package:

```julia
using HTTP

HTTP.request("PATCH", "http://127.0.0.1:8000/patch_stuff").body |> String
```

This will output the string "Stuff to patch", as the response from the `PATCH` request. By sending a request with the
`PATCH` method, our route is triggered. Consequently, we access the response body and convert it to a string, which is
"Stuff to patch".

## Named routes

Genie allows tagging routes with names. This is a very powerful feature, to be used in conjunction with the
`Router.tolink` method, for dynamically generating URLs to various the routes. The advantage of this technique is that
if we refer to the route by name and generate the links dynamically using `tolink`, as long as the name of the route
stays the same, if we change the route pattern, all the URLs will automatically match the new route definition.

In order to name a route we need to use the `named` keyword argument, which expects a `Symbol`.

### Example

```julia
using Genie, Genie.Requests

route("/customers/:customer_id/orders/:order_id", named = :get_customer_order) do
  "Looking up order $(payload(:order_id)) for customer  $(payload(:customer_id))"
end
# [GET] /customers/:customer_id/orders/:order_id => ()
```

We can check the status of our route with:

```julia
julia> routes()
  :get_customer_order => [GET] /customers/:customer_id/orders/:order_id => ()
```

---
**HEADS UP**

For consistency, Genie names all the routes. However, the auto-generated name is state dependent. So if you change the
definition of the route, it's possible that the name will change as well. Thus, it's best to explicitly name the routes
if you plan on referencing them throughout the app.

---

We can confirm this by adding an anonymous route:

```julia
route("/foo") do
  "foo"
end
# [GET] /foo => ()

julia> routes()
  :get_customer_order => [GET] /customers/:customer_id/orders/:order_id => ()
  :get_foo            => [GET] /foo => ()
```

The new route has been automatically named `get_foo`, based on the method and URI pattern.

## Links to routes

We can use the name of the route to link back to it using the `linkto` method.

### Example

Let's start with the previously defined two routes:

```julia
julia> routes()
  :get_customer_order => [GET] /customers/:customer_id/orders/:order_id => ()
  :get_foo            => [GET] /foo => ()
```

Static routes such as `:get_foo` are straightforward to target:

```julia
julia> linkto(:get_foo)
"/foo"
```

For dynamic routes, it's a bit more involved as we need to supply the values for each of the parameters, as keyword
arguments:

```julia
julia> linkto(:get_customer_order, customer_id = 1234, order_id = 5678)
```

This will generate the URL `"/customers/1234/orders/5678"`

The `linkto` function should be used in conjunction with the HTML code for generating links, ie:

```html
<a href="$(linkto(:get_foo))">Foo</a>
```

## Listing routes

At any time we can check which routes are registered with `Router.routes`:

```julia
julia> routes()
 [GET] /foo => getfield(Main, Symbol("##7#8"))()
 [GET] /customers/:customer_id/orders/:order_id => ()
```

### The `Route` type

The routes are represented internally by the `Route` type which has the following fields:

* `method::String` - for storing the method of the route (`GET`, `POST`, etc)
* `path::String` - represents the URI pattern to be matched against
* `action::Function` - the route handler to be executed when the route is matched
* `name::Union{Symbol,Nothing}` - the name of the route
* `context::Module` - an optional context to be used when executing the route handler

## Removing routes

We can delete routes from the stack by calling the `delete!` method and passing the collection of routes and the name
of the route to be removed. The method returns the collection of (remaining) routes

### Example

```julia
julia> routes()
  :get_customer_order => [GET] /customers/:customer_id/orders/:order_id => ()
  :get_foo            => [GET] /foo => ()

julia> Router.delete!(:get_foo)
  :get_customer_order => [GET] /customers/:customer_id/orders/:order_id => ()

julia> routes()
  :get_customer_order => [GET] /customers/:customer_id/orders/:order_id => ()
```

## Matching routes by type of arguments

By default route parameters are parsed into the `payload` collection as `SubString{String}`:

```julia
using Genie, Genie.Requests

route("/customers/:customer_id/orders/:order_id") do
  "Order ID has type $(payload(:order_id) |> typeof) // Customer ID has type $(payload(:customer_id) |> typeof)"
end
```

This will output `Order ID has type SubString{String} // Customer ID has type SubString{String}`

However, for such a case, we'd very much prefer to receive our data as `Int` to avoid an explicit conversion --
_and_ to match only numbers. Genie supports such a workflow by allowing type annotations to route parameters:

```julia
route("/customers/:customer_id::Int/orders/:order_id::Int", named = :get_customer_order) do
  "Order ID has type $(payload(:order_id) |> typeof) // Customer ID has type $(payload(:customer_id) |> typeof)"
end
# [GET] /customers/:customer_id::Int/orders/:order_id::Int => ()
```

Notice how we've added type annotations to `:customer_id` and `:order_id` in the form `:customer_id::Int` and `:order_id::Int`.

However, attempting to access the URL `http://127.0.0.1:8000/customers/10/orders/20` will fail:

```julia
Failed to match URI params between Int64::DataType and 10::SubString{String}
MethodError(convert, (Int64, "10"), 0x00000000000063fe)
/customers/10/orders/20 404
```

As you can see, Genie attempts to convert the types from the default `SubString{String}` to `Int` -- but doesn't know how.
It fails, can't find other matching routes and returns a `404 Not Found` response.

### Type conversion in routes

The error is easy to address though: we need to provide a type converter from `SubString{String}` to `Int`.

```julia
Base.convert(::Type{Int}, v::SubString{String}) = parse(Int, v)
```

Once we register the converter our request will be correctly handled, resulting in `Order ID has type Int64 // Customer ID has type Int64`

## Matching individual URI segments

Besides matching the full route, Genie also allows matching individual URI segments. That is, enforcing that the various
route parameters obey a certain pattern. In order to introduce constraints for route parameters we append `#pattern` at
the end of the route parameter.

### Example

For instance, let's assume that we want to implement a localized website where we have a URL structure like: `mywebsite.com/en`,
`mywebsite.com/es` and `mywebsite.com/de`. We can define a dynamic route and extract the locale variable to serve localized content:

```julia
route(":locale", TranslationsController.index)
```

This will work very well, matching requests and passing the locale into our code within the `payload(:locale)` variable.
However, it will also be too greedy, virtually matching all the requests, including things like static files
(ie `mywebsite.com/favicon.ico`). We can constrain what the `:locale` variable can match, by appending the pattern
(a regex pattern):

```julia
route(":locale#(en|es|de)", TranslationsController.index)
```

The refactored route only allows `:locale` to match one of `en`, `es`, and `de` strings.

---
**HEADS UP**

Keep in mind not to duplicate application logic. For instance, if you have an array of supported locales, you can use that
to dynamically generate the pattern -- routes can be fully dynamically generated!

```julia
const LOCALE = ":locale#($(join(TranslationsController.AVAILABLE_LOCALES, '|')))"

route("/$LOCALE", TranslationsController.index, named = :get_index)
```

---

## Matching several URI segments (wildcard segments)

A route parameter matches a single URI segment: `/photos/:other` handles `/photos/12` but not `/photos/long/path/to/12`.
Since the pattern appended after `#` is a regular expression, a pattern that also matches `/`, like `.+`, turns the
parameter into a wildcard which captures the rest of the path:

```julia
route("/photos/:other#.+") do
  "other = $(params(:other))"
end
```

Now `/photos/12` responds with `other = 12` and `/photos/long/path/to/12` with `other = long/path/to/12`. At least one
character is needed after `/photos/`, so `/photos` itself is not matched by this route.

Wildcard parameters are not limited to the end of the route and a route can have more than one of them:

```julia
route("/books/:section#.+/:title") do
  "section = $(params(:section)), title = $(params(:title))"
end

route("/:version#.+/resources/:name#.+") do
  "version = $(params(:version)), name = $(params(:name))"
end
```

Here `/books/fiction/classics/moby-dick` responds with `section = fiction/classics, title = moby-dick`, and
`/api/v2/resources/users/42` with `version = api/v2, name = users/42`. Matching is greedy: when the URI can be split in
several ways, the leftmost wildcard takes as much as it can.

---
**HEADS UP**

The route is split into segments at each `/` before the patterns are read, so the pattern itself can not contain a `/`:
use `.+` rather than something like `[^/]+/.+`.

---

## The `params` collection

It's good to know that the router bundles all the parameters of the current request into the `params` collection
(a `Dict{Symbol,Any}`). This contains valuable information, such as route parameters, query params, POST payload, the
original `HTTP.Request` and `HTTP.Response` objects, etcetera. In general it's recommended not to access the `params`
collection directly but through the utility methods defined by `Genie.Requests` and `Genie.Responses` -- but knowing
about `params` might come in handy for advanced users.

## Serving static files from other folders

Files placed in the document root (`public/` by default) are served without any route. To expose a folder that lives
somewhere else -- for example the build output of a frontend toolchain -- register a route which captures the rest of
the path and hands it to `serve_static_file`, passing the folder as `root`:

```julia
using Genie, Genie.Router

const DIST = abspath("frontend", "dist")

route("/app/:path#.+") do
  serve_static_file(params(:path); root = DIST)
end
```

With `frontend/dist/assets/css/app.css` on disk, `/app/assets/css/app.css` now responds with the file and the
`Content-Type` matching its extension. The `#.+` pattern lets `:path` span several URI segments, so one route covers the
whole folder, including files added after the route was registered. A path with no matching file gets a `404`, and
a path pointing outside of `root`, such as `/app/../Project.toml`, gets a `401`.

Register one such route per folder to serve several of them. To move the document root itself, set
`Genie.config.server_document_root` to the new folder instead.

## Rendering error pages in the app layout

By default, HTML error pages (404, 500, etc.) are served as standalone pages. To render them inside one of the app's layouts --
for example to keep the header and the footer with the legal links -- set `Genie.config.error_layout` to the name of a layout
in `app/layouts/` and provide a view per error code in `app/resources/errors/views/`:

```julia
Genie.config.error_layout = :app   # uses app/layouts/app.jl.html
```

```html
<!-- app/resources/errors/views/error_404.jl.html -->
<h1>Page not found</h1>
<p>$(vars(:error_message))</p>
```

The views have access to the variables `error_code`, `error_message` and `error_info` through `vars`, e.g. `vars(:error_message)`. As with the default 500 page, the message and
info of a 500 error are only passed to the view in development mode. If the view or the layout for an error can not be rendered,
Genie logs a warning and serves the default error page instead.
