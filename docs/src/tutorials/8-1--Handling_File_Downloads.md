# Handling file downloads

A route can send a file to the browser as a download instead of a page. `Genie.Router.download` builds such a response:
it sets the `Content-Disposition: attachment` header, so the browser saves the content under the given file name rather
than displaying it -- including for text files, which a browser would otherwise render.

There are two methods: one for a file which exists on disk, and one for data generated in memory.

---
**HEADS UP**

`Base` also exports a function called `download`, so after `using Genie, Genie.Router` the unqualified name is
ambiguous. Call the function as `Router.download` (or `Genie.Router.download`).

---

### Example

```julia
using Genie, Genie.Router, Genie.Renderer.Html

mkpath("exports")
write(joinpath("exports", "notes.txt"), "Hello from Genie")

route("/") do
  html("""
  <a href="/download/notes">Download the notes</a><br/>
  <a href="/download/csv">Download the data</a>
  """)
end

route("/download/notes") do
  Router.download("notes.txt", root = "exports")
end

route("/download/csv") do
  csv = "x,y\n1,2\n"
  Router.download(Vector{UInt8}(csv), "data.csv", "text/csv")
end

up()
```

Following either link saves a file instead of navigating away from the page. We can check the responses with `curl`:

```bash
$ curl -i http://localhost:8000/download/notes
HTTP/1.1 200 OK
Content-Type: text/plain
Content-Disposition: attachment; filename=notes.txt
Content-Length: 16

Hello from Genie
```

```bash
$ curl -i http://localhost:8000/download/csv
HTTP/1.1 200 OK
Content-Type: text/csv
Content-Disposition: attachment; filename=data.csv
Content-Length: 8

x,y
1,2
```

## Downloading a file from disk

`Router.download(filepath; root)` sends the file found at `filepath` inside the `root` folder. The `root` keyword
argument is required. The content type is picked from the file extension (`application/octet-stream` when the extension
is not known) and the download is named after the file.

Only files inside `root` are served: if `filepath` points to a file outside of it (for instance through `..`) the
response is an error and the file is not sent. A file which does not exist results in a `404` response.

## Downloading generated data

`Router.download(data, filename, mimetype)` sends content which was produced by the app and does not exist as a file,
like a report or an export. `data` is a `Vector{UInt8}`, so a `String` needs to be converted, as in the example, and
content written to an `IOBuffer` can be passed with `take!(io)`. `filename` is the name the browser saves the download
under.

`mimetype` must be one of the plain MIME types Genie knows about, such as `"text/csv"`, `"application/json"`,
`"application/pdf"` or `"application/octet-stream"`, without parameters like `; charset=utf-8`. Any other value is
logged as `415 Unsupported Media Type` and no download is sent.
