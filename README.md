# mongodb

A MongoDB driver for [BinX](https://github.com/binx-lang/compiler), written in BinX.

```sh
binx add github.com/binx-packages/mongodb
```

```
import mongodb.{Document, Id}

#[Document(collection: "cafes")]
type Cafe {
  #[Id]
  id: String = ""
  name: String = ""
  city: String = ""
  seats: Int = 0
}

fn main() -> ! {
  let client = mongodb.connect("mongodb://localhost:27017")
  let cafes = Cafe.on(client.database("shop"))

  let _ = cafes.insert(Cafe(name: "Le Matin", city: "Montreal", seats: 40))

  for c in cafes.find(mongodb.equals("city", "Montreal").at_least("seats", 30)).sort("name").all()? {
    print("{c.name}: {c.seats} seats")
  }

  client.close()
}
```

What it does, in short:

- **Types of yours as documents**, read and written without a step between, and `Doc`, a document of any shape. All of BSON, with Extended JSON.
- **Filters and changes with a function for each operator.** A value stays a value: text that arrives from a visitor can't become an operator.
- **One server, replica sets, sharded clusters and load balancers**, found and followed by themselves, with a pool of connections for each server.
- **Second tries** of reads and writes when a server steps down or a connection is lost, never writing twice.
- **Transactions**, sessions, snapshots, and streams of changes that go on after a failure.
- **Files of any size** (GridFS).
- **One limit of time** for a whole operation, whatever it has to ask.
- **Failures with a kind**: `Conflict` for a duplicate, `NotFound`, `Unavailable`. A program reacts to the kind, and the server's code is in the fields.
- **Hooks** for logs, traces and every command, without a password in any of them.

Whole programs to copy are in [examples](examples): [cafes.bx](examples/cafes.bx) (types, questions, changes, totals), [orders.bx](examples/orders.bx) (a transaction), [changes.bx](examples/changes.bx) (a stream of changes) and [files.bx](examples/files.bx).

## Contents

- [Connecting](#connecting)
- [Your types as documents](#your-types-as-documents)
- [Documents of any shape](#documents-of-any-shape)
- [Filters](#filters)
- [Values from people](#values-from-people)
- [Finding](#finding)
- [Writing](#writing)
- [Changes to a document](#changes-to-a-document)
- [Many writes at once](#many-writes-at-once)
- [Pipelines](#pipelines)
- [Transactions and sessions](#transactions-and-sessions)
- [Following changes](#following-changes)
- [Files](#files)
- [Indexes](#indexes)
- [Databases and collections](#databases-and-collections)
- [Which server, and how sure](#which-server-and-how-sure)
- [Limits of time](#limits-of-time)
- [Second tries](#second-tries)
- [Failures](#failures)
- [Logs, traces and events](#logs-traces-and-events)
- [Logging in](#logging-in)
- [Settings](#settings)
- [Every type](#every-type)
- [Limits](#limits)
- [Speed](#speed)
- [Tests](#tests)
- [License](#license)

## Connecting

`mongodb.connect(address)` takes a connection string:

```
mongodb://user:password@host1:27017,host2:27017/shop?replicaSet=rs0&tls=true
mongodb+srv://user:password@cluster.example.com/shop
```

With `mongodb+srv://`, DNS lists the servers, and TLS is on. Escape special characters in the name and the password: `@` is `%40`, `:` is `%3A`, `/` is `%2F`.

`connect` fails when the address is wrong. It doesn't wait for a server: `client.ping()` says whether one is there.

An option that this package doesn't know is refused, and so is a value that an option can't have, so a typo is never ignored. No failure repeats the address, which has a password in it.

`mongodb.settings(address)` gives the [settings](#settings) that an address asks for, to change before connecting:

```
var s = mongodb.settings("mongodb://localhost:27017/shop")
s.max_pool_size = 20
let client = mongodb.connect_with(s)
```

A client is for the whole program: every process may use the same one, and it has a pool of connections for each server.

| Function | Gives |
|---|---|
| `client.database(name)` | A database. Nothing is asked of the server. |
| `client.default_database()` | The one that the address names. |
| `client.databases()`, `databases_with(filter)`, `database_names()` | The databases that are there, with `name`, `bytes` and `empty`; those that a filter fits; only their names. |
| `client.ping()` | Fails when no server answers. |
| `client.topology()` | What is known of the servers now: its `kind`, and `servers`, each with `address`, `kind`, `tags`, `rtt_us`. |
| `client.settings()` | The settings it was made with. |
| `client.session()`, `session_with(o)` | A [session](#transactions-and-sessions). |
| `client.bulk()`, `bulk_with(o)` | [Writes to several collections](#many-writes-at-once). |
| `client.watch()`, `watch_with(p, o)` | [Changes](#following-changes) in every database. |
| `client.close()` | Closes every connection. |

## Your types as documents

`#[Document]` above a type makes it one that can be read and written. Every field needs a default value: it's what a field that isn't in the document gets.

```
#[Document]
type Address {
  street: String = ""
  city: String = ""
}

#[Document(collection: "cafes")]
type Cafe {
  #[Id]
  id: String = ""
  name: String = ""
  tags: List[String] = []
  opened: time.Time? = none

  #[Field(name: "phone_number", omit_empty: true)]
  phone: String = ""

  #[One]
  address: Address = Address()
}
```

`Cafe.on(db)` is its collection. Without `collection`, the name is the type's: `order_line` for `OrderLine`.

| Mark | What it says |
|---|---|
| `#[Document(collection:, complete:, omit_empty:)]` | `complete`: a field that is missing is a failure, except an optional one. `omit_empty`: fields that hold nothing aren't written. |
| `#[Id]` | The field is the document's `_id`. A `String` is kept as an ObjectId, and an empty one gets a new id when it's inserted. `#[Id(kind: "as_is")]` keeps the text, `"uuid"` a UUID. |
| `#[Field(name:, alias:, kind:, skip:, omit_empty:, required:)]` | Another name in the document; an old name that is read too; how it's kept (`"object_id"`, `"uuid"`, `"long"` for always 64 bits); left out; not written when empty; must be there. |
| `#[One]` | The field is another `#[Document]` type, or an optional one. |
| `#[Many]` | The field is a list of them. |

A date that isn't optional can begin at `mongodb.EPOCH`, the first of January 1970.

The functions that a `#[Document]` type gets, whose names its fields can't have: `on(db)`, `form()` (how it's read, for a collection or a pipeline: `cafes.aggregate(p).reading(City.form())`), `to_doc()`, `from_doc(d)`, `bson()` and `from_bson(bytes)`.

A field whose value doesn't fit is a failure that names it.

## Documents of any shape

`Doc` is a document whose fields nobody declared, and `db.collection("cafes")` gives a collection of them.

```
let d = Doc().with("name", "Brise").with("seats", 65).with("tags", ["wifi", "music"])
print(d.string("name") ?? "")
print((d.at("tags.0") ?? mongodb.Null).shown())
```

- `with(name, value)` and `without(name)` give a new document; `put(name, value)` changes a `var`; `merged(other)` puts one over another.
- `get(name)`, `at("address.city")`, `has(name)`, `len()`.
- `string`, `int`, `float`, `decimal`, `bool`, `bytes`, `id`, `time`, `doc`, `list`, `strings`: the field as that type, or `none` when it's another.
- `text()` writes it as relaxed Extended JSON, `canonical()` as the canonical one, and `json()` as plain JSON, for people and other programs. `into()` fills a type from it, `to_bytes()` gives BSON.
- `mongodb.parse(text)` reads Extended JSON, `mongodb.decode(bytes)` BSON.

A field's value is a `mongodb.Value`, with a case for each type of BSON:

`Null`, `Bool`, `Int32`, `Int64`, `Double`, `Text`, `Nested` (a document), `Array`, `Binary` (with its subtype), `Oid`, `Moment` (a date, milliseconds since 1970), `Exact` (a decimal of 34 digits), `Regex`, `Timestamp`, `Code`, `ScopedCode`, `MinKey`, `MaxKey`, and three that old programs wrote: `Undefined`, `Symbol`, `Pointer`.

BinX values become one by themselves. An `Int` is written in the smallest size that holds it.

| Function | Gives |
|---|---|
| `mongodb.new_id()` | A new `ObjectId`. `text()` is its 24 letters, `time()` when it was made. |
| `mongodb.id(text)` | The `ObjectId` of a text; `Invalid` when it isn't one. |
| `mongodb.uuid(text)` | A UUID as a value. |
| `mongodb.Decimal128.from(text)`, `.of(decimal)` | A decimal of 34 digits. |
| `mongodb.floats_vector(list)`, `small_vector`, `bits_vector` | A vector, for searching by likeness. `value.vector()` reads one. |
| `mongodb.decode_with(bytes, Limits(...))` | A document from bytes nobody should trust: `max_depth` (200), `max_size` (48 MB), `max_values` (4 million). |

## Filters

A filter begins with `mongodb.equals`, `mongodb.either` or `mongodb.all()`, which fits every document. Each condition after it must be true as well:

```
mongodb.equals("city", "Montreal").at_least("seats", 30).exists("opened")
```

| Conditions | |
|---|---|
| `equals`, `differs`, `more_than`, `at_least`, `less_than`, `at_most` | Compare a field with a value. |
| `one_of(field, list)`, `none_of(field, list)` | Any of these values, or none of them. |
| `exists(field)`, `missing(field)`, `of_type(field, "string")` | What is there. |
| `starts_with(field, text)`, `has_text(field, text)`, `has_text_ignoring_case(field, text)` | The text means itself, whatever signs are in it. |
| `matches(field, pattern, options)` | A regular expression that your program wrote. |
| `text(words)`, `text_with(words, language, capitals, accents)` | The words of a text index. |
| `has_all(field, list)`, `count_is(field, n)`, `has_item(field, filter)` | About a list. |
| `remainder(field, by, rest)`, `bits_set`, `bits_clear`, `any_bit_set`, `any_bit_clear` | About whole numbers. |
| `near(field, longitude, latitude, meters)`, `around(...)`, `within(field, shape)`, `crosses(field, shape)` | About places. |
| `either(filters)`, `neither(filters)`, `also(filter)` | Filters together. |
| `with_operator(field, operator, value)`, `expression(doc)` | An operator that has no function here. |

`mongodb.filter('{"seats": {"$gte": 30}}')` reads a filter that your program wrote as JSON, and `mongodb.raw_filter(doc)` takes a document.

## Values from people

In MongoDB an operator is a document, `{"$ne": ""}`. A program that puts what it received into a filter can be asked for things it never meant. Here:

- **A value is always a value.** `equals("password", x)` with a document in `x` looks for that document, and no operator in it is obeyed. It goes to the server under `$eq`.
- **The names of operators and fields are your program's text.** `mongodb.filter(json)`, `change_from(json)`, `pipeline_from(json)` and `expression(json)` take only text that the program wrote: the compiler refuses one that came from outside.
- **What is obeyed as it is says so by its name:** `raw_filter`, `raw_change`, `with_operator`, `expression`, `stage`, `run`. Never give those a document that came from somebody else.
- `starts_with` and `has_text` escape the signs of regular expressions.

## Finding

`find(filter)` is a question. Its choices come after it, and then how to read the answer.

```
let newest = cafes.find(mongodb.all()).sort_down("opened").limit(10).all()
```

| To read it | |
|---|---|
| `all()` | A list. |
| `first()` | The first one, or `none`. |
| `one()` | The first one, or the failure `NotFound`. |
| `each(f)` | Gives each document to a function, in batches: for more than fits in memory. |
| `cursor()` | One by one: `next()` until it gives `none`, `next_now()`, `is_open()`, `all()`, `close()`. |
| `count()`, `distinct(field)` | How many, and the different values of a field. |
| `explain("executionStats")` | How the server finds them. |

| Choices | |
|---|---|
| `sort(field)`, `sort_down(field)`, `sort_by_score()` | The order. A second field decides between equal ones. |
| `limit(n)`, `skip(n)`, `batch_size(n)` | How many. |
| `only(fields)`, `without(fields)`, `some_items(field, n)`, `with_score(name)`, `fields(doc)` | Which fields come. |
| `hint(index)`, `least(key)`, `most(key)`, `collation(c)`, `allow_disk(on)`, `variables(doc)` | How it's done. |
| `tail("TailableAwait")`, `wait(ms)`, `keep_open()` | For a capped collection: the cursor stays open for new documents. |
| `only_keys()`, `show_record_id()`, `allow_partial()` | Details. |
| `reading(form)` | The same documents as another type. |

On the collection itself: `get(id)` (`NotFound` when there's none), `count(filter)`, `estimated_count()`, `distinct(field, filter)`. A text of 24 letters is a text for `get`: `cafes.get(mongodb.id(text))` looks for the ObjectId.

`Collation(locale: "fr_CA", strength: 1)` compares as a language does, here without capitals and accents. Its other fields: `case_level`, `case_first`, `numbers` ("10" after "9"), `ignore_punctuation`, `ignored`, `backwards`.

## Writing

| Function | Gives |
|---|---|
| `insert(item)` | The new `_id`. `Conflict` when it's taken. |
| `insert_all(items)` | The ids. The first that fails ends it. |
| `insert_with(items, BulkOptions(...))` | A `Written`. |
| `update(filter, change)`, `update_all(filter, change)` | An `Updated`: `matched`, `modified`, `upserted`. The first document, or every one. |
| `replace(filter, item)` | An `Updated`. The `_id` stays. |
| `delete(filter)`, `delete_all(filter)` | How many went. |
| `find_and_update(filter, change)`, `find_and_replace(filter, item)`, `find_and_delete(filter)` | The document as it was, or `none`. |

Each has a form that takes options, `update_with(filter, change, UpdateOptions(upsert: true))`:

- `UpdateOptions`: `upsert` (makes a document when none fits), `sort` (which one of several; MongoDB 8.0), `hint`, `collation`, `variables`, `skip_rules`.
- `DeleteOptions`: `hint`, `collation`, `variables`.
- `FindAndOptions`: `new` (the document as it is after), `upsert`, `sort`, `fields`, `hint`, `collation`, `variables`, `skip_rules`.

## Changes to a document

A change begins with `mongodb.set(field, value)` or `mongodb.change()`, and others follow:

```
mongodb.set("city", "Laval").add("visits", 1).push_new("tags", "terrace").set_now("updated")
```

- `set`, `set_all(doc)`, `set_when_new` (only when an upsert makes the document), `unset`, `rename`
- `add`, `multiply`, `at_most`, `at_least`, `bits_and`, `bits_or`, `bits_xor`, `set_now` (the server's clock)
- `push`, `push_all`, `push_with(field, items, PushOptions(at:, keep:, sort_by:, down:))`, `push_new`, `push_all_new`, `drop_first`, `drop_last`, `pull`, `pull_all`, `pull_where(field, filter)`
- `only_items(name, filter)`: which items `lines.$[name]` means
- `with_operator(operator, field, value)`: one that has no function here

`mongodb.computed(pipeline)` works a change out from the document itself, `mongodb.change_from(json)` reads one your program wrote, and `mongodb.raw_change(doc)` takes a document.

## Many writes at once

```
var b = cafes.bulk()
b.insert(Cafe(name: "Brise", city: "Montreal"))
b.update(mongodb.equals("name", "Le Matin"), mongodb.set("seats", 44))
b.delete(mongodb.equals("name", "Chez Rosalie"))
let done = b.run()
print("{done.inserted} {done.modified} {done.deleted}")
```

A `Bulk` has `insert`, `update`, `update_all`, `replace`, `delete`, `delete_all`, and `update_with`, `replace_with`, `delete_with` with options. Writes of one kind travel together, in as many messages as they need.

`client.bulk()` is the same for several collections, in one command (MongoDB 8.0): each function takes the collection first, `b.insert(cafes, item)`.

`BulkOptions`:

- `ordered` (true): one after the other, and the first that fails ends it. Without order, the others are still done.
- `report`: the writes that failed are in the result's `errors`, and `run` doesn't fail for them.
- `each`: the result's `each` says what every write did. Only for a client's bulk.
- `skip_rules`, `variables`.

`Written` has `inserted`, `matched`, `modified`, `deleted`, `upserted`, `ids`, `upserts`, `errors` (each with `index`, `code`, `message`, `key_index`, `keys`), `concern`, `each`, and `answered`, false for writes that wait for no answer.

## Pipelines

A pipeline is worked out by the server, step by step:

```
let by_city = mongodb.pipeline()
  .matching(mongodb.all().at_least("seats", 10))
  .group("city", [mongodb.how_many("cafes"), mongodb.average("seats", mongodb.field("seats"))])
  .sort_down("cafes")

for c in cafes.aggregate(by_city).reading(City.form()).all()? {
  print("{c.name}: {c.cafes}")
}
```

- Which documents: `matching(filter)`, `limit`, `skip`, `sample(n)`, `sort`, `sort_down`
- Their fields: `only`, `without`, `put(field, expression)`, `replace_with(expression)`, `unwind(field)`, `unwind_with(field, index, keep_empty)`
- Groups: `group(field, totals)`, `group_by(expression, totals)`, `bucket`, `bucket_evenly`, `count_by(field)`, `count(name)`, `facet(parts)`
- Other collections: `lookup(from, local, foreign, name)`, `lookup_with(..., steps)`, `union(collection, steps)`, `out(name)`, `merge(into, MergeOptions(database:, on:, matched:, not_matched:))`
- Searching by likeness: `vector_search(VectorSearch(index:, path:, query:, limit:, candidates:, exact:, filter:))`
- `stage(name, doc)`: a step that has no function here

Totals: `sum`, `how_many`, `average`, `lowest`, `highest`, `first_of`, `last_of`, `collected`, `collected_once`, and `total(name, operator, expression)`.

Expressions: `field(name)`, `literal(value)`, then `plus`, `minus`, `times`, `divided_by`, `or_else`, `date_text(format, zone)`; `expression(json)` for any other.

`aggregate(p)` takes the same choices as `find`, where they make sense, and `run()` is for a pipeline that keeps its results on the server. `mongodb.pipeline_from(json)` reads one that your program wrote.

## Transactions and sessions

Everything in a transaction is done, or none of it. It needs a replica set (one member is enough) or a sharded cluster.

```
let id = shop.transaction(fn(db) => place_order(db, "latte", 2))
```

The function gets a database whose operations are part of the transaction, and what it gives comes back. A failure gives everything up. **The function may run more than once**, when another transaction was in the way: do nothing in it but ask the database. It may also give nothing (`-> !`).

`transaction_with(TransactionOptions(...), work)` has `level`, `write`, `read` and `max_commit_ms`. What isn't said comes from the settings. Inside a transaction, operations take its write concern and read from the primary, whatever the collection prefers.

By hand, with a session:

```
let s = client.session()
s.start()
let _ = cafes.in_session(s).insert(cafe)
s.commit()
s.close()
```

`start()`, `start_with(o)`, `commit()`, `abort()`, `in_transaction()`, and `run(o, limit_ms, work)`, which does it all with `limit_ms` for the whole.

**A session also makes operations see each other**, on any member: a read after a write sees it, even on a copy (`causal`, on by default). That doesn't hold for writes that wait for no answer. `last_time()` and `advance(time)` pass it on to another session.

`SessionOptions(snapshot: true)` reads everything as it was at one moment (MongoDB 5.0), and can't write. `snapshot_time()` tells that moment, and `snapshot_time: moment` reads it again in another session. `transactions` are the options for its transactions.

## Following changes

`cafes.watch()` follows a collection, `db.watch()` a database, `client.watch()` everything. It needs a replica set or a sharded cluster.

```
var stream = cafes.watch()
while true {
  let change = stream.next()
  print("{change.kind}: {change.id.shown()}")
}
```

A stream goes on by itself after a failure that passes, from the last change it gave. `resume_token()` is that place: keep it, and `WatchOptions(after: token)` goes on there when the program starts again.

`watch_with(pipeline, WatchOptions(...))` chooses among the changes, and has `full` (`"updateLookup"`, `"whenAvailable"`, `"required"`: updates bring the whole document), `before` (the document as it was), `after`, `after_invalidated`, `since`, `wait_ms`, `batch_size`, `collation`, `expanded`.

A `ChangeEvent` has `kind` (`"insert"`, `"update"`, `"replace"`, `"delete"`, `"invalidate"`...), `id`, `key`, `document`, `before`, `updated`, `removed`, `database`, `collection`, `token` and `all`. `next_now()` asks once and gives `none` when nothing happened.

## Files

A file larger than a document can be is kept in pieces (GridFS):

```
let files = shop.files()
let id = files.upload("menu.txt", data)
let same = files.download(id)
```

| Function | |
|---|---|
| `upload(name, bytes)`, `upload_with(name, bytes, FileOptions(id:, metadata:, chunk_bytes:))` | Keeps a file, and gives its id. |
| `open_upload(name, options)` | One that arrives in parts: `write(bytes)`, then `finish()` or `abort()`. Nobody sees it before `finish`. |
| `download(id)`, `download_named(name, revision)` | The whole file. Revision -1 is the newest, 0 the first. |
| `open_download(id)`, `open_named(name, revision)`, `open_part(id, from, to)` | Piece by piece: `next()`, `all()`, `close()`. |
| `file(id)`, `find(filter)` | What a file is: `id`, `name`, `length`, `chunk_bytes`, `uploaded`, `metadata`. |
| `rename(id, name)`, `rename_all(name, to)`, `delete(id)`, `delete_named(name)`, `drop()` | |

An upload that fails takes its pieces away, and never those of another file with the same id. `files_with(BucketOptions(name:, chunk_bytes:))` is another bucket.

## Indexes

```
let _ = cafes.create_index(mongodb.Index(unique: true).and("city", "1").and("name", "1"))
```

`mongodb.index(field)` is one of a single field, `index_of(field, kind)` of another kind: `"1"`, `"-1"`, `"hashed"`, `"text"`, `"2dsphere"`, `"2d"`, `"wildcard"`. `and(field, kind)` adds a field.

An `Index` has `name`, `unique`, `sparse`, `hidden`, `expire_seconds` (documents go away by themselves), `only` (a filter: only those documents), `collation`, `weights`, `language`, `language_field`, `projection`, `bits`, `least`, `most`, `storage`, `version`, `text_version`, `sphere_version`, `commit_quorum`.

`create_index`, `create_indexes`, `indexes()`, `drop_index(name)`, `drop_indexes()`. For search indexes: `create_search_index(SearchIndex(definition:, name:, kind:))`, `create_search_indexes`, `search_indexes(name)`, `update_search_index(name, definition)`, `drop_search_index(name)`.

## Databases and collections

- `db.collection(name)`, `db.collection_of(name, Cafe.form())`, `cafes.reading(form)`; `mongodb.raw_form()` reads documents as bytes.
- `db.collections()`, `collections_with(filter)`, `collection_names()`, `db.drop()`, `cafes.drop()`, `cafes.rename(name, over)`
- `db.create_collection(name, CollectionOptions(...))`: `capped_bytes`, `capped_documents`, `rules`, `validation`, `on_break`, `time_series` (`TimeSeries(time:, about:, granularity:, bucket_seconds:)`), `expire_seconds`, `clustered`, `clustered_name`, `keep_images`, `view_on` with `steps`, `collation`, `storage`, `index_storage`
- `db.run(doc)` sends any command, and `db.run_cursor(doc, Batches(size:, limit:, wait_ms:, time:, tailable:))` one whose answer has a cursor. `db.aggregate(p)` is for a pipeline that begins without a collection.

## Which server, and how sure

A client, a database, a collection and a question each have these, and give a new one with the choice in it:

```
let calm = cafes.prefers(mongodb.ReadPreference("secondaryPreferred")).reads_at("majority").within(2_000)
```

| Function | |
|---|---|
| `prefers(ReadPreference(mode, tags:, max_staleness_seconds:))` | Which servers reads may go to: `"primary"`, `"primaryPreferred"`, `"secondary"`, `"secondaryPreferred"`, `"nearest"`. `tags` choose among them, and `max_staleness_seconds` (90 or more) leaves out copies that are behind. |
| `reads_at(level)` | `"local"`, `"available"`, `"majority"`, `"linearizable"`, `"snapshot"`. |
| `writes_with(WriteConcern(w:, journal:, timeout_ms:))` | When a write counts as done: `"majority"`, a number, or a rule's name. `"0"` waits for no answer. |
| `within(ms)` | [A limit of time](#limits-of-time). |
| `in_session(s)` | [A session](#transactions-and-sessions). |
| `comment(text)` | Kept in the server's logs. |
| `option(name, value)` | A field that this package doesn't know yet, in each command. |

## Limits of time

`within(ms)`, or `timeoutMS` in the address, is for a whole operation: finding a server, waiting for a connection, every try, every command. The server is told how long it has. An operation that takes longer fails with `Unavailable`, and `"yes"` in the field `timeout`.

- A cursor's limit counts until its last document. `time_for(mongodb.EachBatch)` gives each call of `next` the whole limit again.
- A transaction's limit is for everything in it. An operation inside can have a shorter one. Giving it up has time of its own.
- `within(0)` is no limit. A transaction without one begins again for `transaction_ms`, two minutes.
- A cursor that ran out of time is over, and the server is told to forget it.

`socketTimeoutMS` is for one answer, and has no effect on an operation that has a limit.

## Second tries

A read is tried again when the connection is lost or the server steps down, and so is a write to one document: the server recognizes the second try, and it isn't done twice. `update_all` and `delete_all` are sent once. `retryReads=false` and `retryWrites=false` turn it off.

A server that says that it's overloaded is asked again after a pause, `maxAdaptiveRetries` times (2).

## Failures

| Kind | When |
|---|---|
| `Conflict` | A duplicate key; a name that's there already; two transactions that write to one document. |
| `NotFound` | `get` and `one` without a document; no such file, index or cursor. |
| `Invalid` | The question or the change can't be, or a document doesn't fit its type. |
| `Unauthorized`, `Forbidden` | The server doesn't know this user, or doesn't allow it. |
| `Unavailable` | No server, a lost connection, or the time is over. |
| `Failed` | Anything else. |

```
let _ = cafes.insert(cafe) catch Conflict(e) {
  print("taken: {e.fields["keys"] ?? ""}")
  return
}
```

`fields` has the server's `code`, `code_name` and `message`, its `address`, the `labels` that say what may be tried again, `timeout`, and for a duplicate the `index` and its `keys`. The value that was there already isn't told: it may be somebody's email.

## Logs, traces and events

`settings.hooks` are functions of yours, each called when it's given:

```
var s = mongodb.settings(address)
s.hooks.log = fn(level, line) => print("{level}: {line}")
s.hooks.command_done = fn(c) => print("{c.name}: {c.microseconds} us")
```

| Hook | Gets |
|---|---|
| `log` | A level and a line for people. |
| `command_started`, `command_done` | Every command: `name`, `database`, `command` or `reply`, `microseconds`, `failure`, `address`, `connection`, `request`, `operation`. |
| `pool` | What happens to connections. |
| `servers` | What is learned of the servers. |
| `trace_start`, `trace_end` | A whole operation, for OpenTelemetry. The package [observe](https://github.com/binx-packages/observe) has a pair: `observe.db_start` and `observe.db_end`. |

No hook gets a password or a token: a command that carries one is told without its words. `command_started` and `command_done` do get your documents; `trace_start` and `trace_end` never do.

## Logging in

| `authMechanism` | |
|---|---|
| not given | SCRAM-SHA-256, or SCRAM-SHA-1 for an old user. |
| `SCRAM-SHA-256`, `SCRAM-SHA-1` | Only that one. The server also has to prove that it knows the password. |
| `MONGODB-X509` | The certificate in `tlsCertificateKeyFile`. |
| `PLAIN` | The password as it is, for LDAP: only inside TLS, or to this computer. |
| `MONGODB-AWS` | Keys of Amazon's cloud, given or looked for where its own programs look. |
| `MONGODB-OIDC` | A token of an identity provider, from Azure, Google Cloud, Kubernetes, a file, or a function of yours: `oidc_token` for a program, `oidc_person` when somebody is in front of it. |

With `tls=true`, certificates are always checked: name, dates and authority.

## Settings

Those of the address have the same names in every driver. `mongodb.settings(address)` has them as fields, and some more. Times are in milliseconds.

| In the address | Field | Default |
|---|---|---|
| `replicaSet` | `replica_set` | found out |
| `directConnection` | `direct` | `false` |
| `loadBalanced` | `load_balanced` | `false` |
| `srvServiceName`, `srvMaxHosts`, `srvAllowedHostsSuffix` | `srv_service`, `srv_max_hosts`, `srv_allowed_suffix` | `mongodb`, all, the address's domain |
| `authMechanism`, `authSource`, `authMechanismProperties` | `mechanism`, `auth_source`, and those of [AWS and OIDC](#logging-in) | |
| `tls`, `tlsCAFile`, `tlsCertificateKeyFile` | `tls`, `tls_ca_file`, `tls_certificate_key_file` | `false` (`true` with `mongodb+srv`), the system's |
| `maxPoolSize`, `minPoolSize`, `maxConnecting` | `max_pool_size`, `min_pool_size`, `max_connecting` | 100, 0, 2, for each server |
| `maxIdleTimeMS`, `waitQueueTimeoutMS` | `max_idle_ms`, `wait_queue_ms` | no limit |
| `connectTimeoutMS` | `connect_ms` | 10,000 |
| `serverSelectionTimeoutMS` | `selection_ms` | 30,000 |
| `timeoutMS`, `socketTimeoutMS` | `timeout_ms`, `socket_ms` | no limit |
| `heartbeatFrequencyMS`, `serverMonitoringMode` | `heartbeat_ms`, `watching` | 10,000, `auto` |
| `localThresholdMS` | `local_threshold_ms` | 15 |
| `compressors`, `zlibCompressionLevel` | `compressors`, `zlib_level` | none; `zstd`, `snappy` and `zlib` |
| `appName` | `app_name` | |
| `readPreference`, `readPreferenceTags`, `maxStalenessSeconds` | `read` | `primary` |
| `readConcernLevel` | `read_level` | the server's |
| `w`, `journal`, `wTimeoutMS` | `write` | the server's |
| `retryReads`, `retryWrites` | `retry_reads`, `retry_writes` | `true` |
| `maxAdaptiveRetries`, `enableOverloadRetargeting` | `overload_retries`, `overload_other_server` | 2, `false` |
| `proxyHost`, `proxyPort`, `proxyUsername`, `proxyPassword` | `proxy_host`, `proxy_port`, `proxy_user`, `proxy_password` | no proxy (SOCKS5) |

Only as fields: `choose` (a function that gets the servers an operation may go to and gives those that will do), `library` and `library_version` (of a library built on this one, for the server's logs), `api` (`ServerApi(version: "1", strict:, deprecation_errors:)`, the versioned API), `hooks`, `transaction_ms` (120,000), `check_idle_ms` (1,000: a connection that rested longer is looked at first), `srv_rescan_ms` (60,000), `srv_check`, `dns_servers`, `zstd_level` (3), `plain_without_tls`, `oidc_hosts`, `read_level_named`, and what a server may send: `max_message` (50 MB), `max_depth` (200), `max_values` (4 million).

## Every type

What the names in the editor's list are. An option of one of these kinds also takes its text: `level: "majority"` is `ReadLevel.Majority`.

| Name | What it is |
|---|---|
| `Client`, `Database`, `Collection` | The connection, and the two places inside it |
| `Find`, `Aggregate` | A question that wasn't asked yet: each function gives a new one with a choice more |
| `Cursor` | Documents one by one, while they arrive. `TimeFor`: whether `within` counts all of it or each batch. `Tail`: whether it stays open at the end of a capped collection |
| `Filter`, `Change`, `Pipeline` | What to look for, what to change, and the steps of `aggregate`. `BsonType`: the kinds that `of_type` asks for |
| `Expression`, `Total` | What a pipeline puts in a field, and one field of what `group` gives |
| `Matched`, `NotMatched` | What `merge` does with a document that the other collection has, and with one that it hasn't |
| `Doc`, `Value` | A document of any shape, and any value in it. `Valued` is the interface of what `with("city", ...)` takes: a type of yours can be one, with `to_bson` |
| `Kind` | How a `#[Field]` is stored: as an ObjectId, a UUID, always in 64 bits |
| `Vector` | Numbers for a vector search: `floats_vector`, `small_vector` (one byte each) and `bits_vector` make one |
| `Form`, `Raw` | How documents become values of a type (`Cafe.form()`), and a document as the bytes that came |
| `Bulk`, `ClientBulk` | Writes to one collection, or to any of them, sent together. `WriteDone` and `WriteError` say how each one went |
| `Explained` | What `explain` tells: only the plan, or also what happened when it ran |
| `Session` | A chain of operations, and its transactions |
| `Changes`, `ChangeEvent` | What `watch` gives. `ChangeKind`: what happened. `FullDocument` and `BeforeDocument`: whether the whole document comes too, as it is now and as it was |
| `Bucket`, `Upload`, `Download`, `StoredFile` | Files in the database: the place, one on its way in, one on its way out, and what is known of it |
| `Index`, `IndexInfo`, `IndexKind`, `SearchKind` | An index to make, one that is there, and how a field is in it |
| `CollectionInfo`, `DatabaseInfo` | One that is there. `Granularity`, `Validation`, `OnBreak`: options of a new collection |
| `ReadPreference`, `ReadMode`, `ReadLevel`, `WriteConcern` | Which server answers, and how sure a read or a write is |
| `Host`, `Compressor`, `Mechanism`, `Watching` | Settings: a server's place, how messages are made smaller, how to log in, how the servers are watched |
| `Token`, `TokenAsked`, `TokenSource` | Logging in with OIDC: the token, what your function is told, and where else it can come from |
| `Topology`, `TopologyKind`, `Server`, `ServerKind` | What the client knows of the servers |
| `CommandStarted`, `CommandDone`, `PoolEvent`, `PoolChange`, `ServerEvent`, `ServerChange`, `LogLevel` | What the functions of `Hooks` are told |

`mongodb.parse_value(text)` reads one value from JSON, as `parse` does a document. An `ObjectId` answers `valid()`: whether it's 24 hex digits; a `Decimal128` answers `is_nan()` and `is_infinite()`. `update_all`, `delete_all`, `find_and_update`, `find_and_replace` and `find_and_delete` have a twin that ends in `_with` and takes options.

## Limits

- **No encryption of fields by the client** (Client-Side Field Level Encryption, Queryable Encryption).
- **No Kerberos** (`GSSAPI`), no Unix sockets, no password on a key file.
- **TLS can't be made less strict.** `tlsInsecure`, `tlsAllowInvalidCertificates` and `tlsAllowInvalidHostnames` are refused when they're on. For a certificate of your own, `tlsCAFile`.
- **Nobody is asked whether a certificate was taken back** (OCSP, revocation lists).
- **A snapshot session refuses writes** before it asks the server.
- **Values that are usual aren't sent**: `ordered: true`, `multi: false`. The server does the same without them.
- MongoDB 4.2 is the oldest server it talks to. The tests run against 6.0, 7.0 and 8.0.

## Speed

The same work with this package, the official Rust crate (mongodb 3.11.0, Rust 1.100.1, LTO) and the official Go driver (2.11.0, Go 1.25.4), in nanoseconds for one, on an Apple M1 with macOS. "Tuned" is `binx build --unchecked`. The server is MongoDB 8.0 in Docker on the same machine, and each program may open 100 connections. Five runs of each program, taking turns, with 3 to 10 turns inside each: the best and the middle one. [bench/run.sh](bench/run.sh) does it all. The load was 3 at the start and 7 at the end, partly from other programs.

| ns for one, best / middle | mongodb | mongodb (tuned) | Rust | Go |
|---|---|---|---|---|
| insert one | 152,551 / 199,726 | 179,987 / 206,683 | 189,763 / 211,254 | 178,202 / 200,776 |
| insert 10,000 at once | 3,756 / 4,101 | 3,705 / 4,081 | 3,450 / 3,696 | 4,674 / 5,361 |
| find by id, 1 process | 176,038 / 193,622 | 169,342 / 197,436 | 194,562 / 210,964 | 184,864 / 201,238 |
| find by id, 64 processes | 40,564 / 52,024 | 33,631 / 49,982 | 39,371 / 48,356 | 45,304 / 53,222 |
| read 100,000 into a type | 1,771 / 1,885 | 1,729 / 1,804 | 1,645 / 1,708 | 4,645 / 4,732 |
| BSON: a type written | 645 / 670 | 644 / 664 | 529 / 554 | 1,421 / 1,476 |
| BSON: a type read | 1,378 / 1,414 | 1,295 / 1,335 | 1,121 / 1,160 | 2,659 / 2,758 |
| BSON: a free document read | 1,254 / 1,324 | 1,216 / 1,353 | 1,925 / 2,055 | 5,145 / 5,342 |
| BSON: a free document written | 1,022 / 1,101 | 1,009 / 1,084 | 527 / 574 | 1,262 / 1,385 |

- **Asking one thing at a time** takes what the server and the way there take: the three are within the noise of the machine.
- **Reading** many documents into a type is more than twice as fast as Go, and 8% behind Rust. A free document is read a third faster than Rust, and four times as fast as Go.
- **Writing** a type is more than twice as fast as Go, and Rust is a fifth faster still. A free document takes a fifth less than Go, and twice what Rust takes. A large insert is 20% faster than Go and 9% behind Rust.

## Tests

```sh
./test.sh                        # MongoDB 8.0
MONGO_VERSION=7.0 ./test.sh      # another version
./test.sh --all                  # 6.0, 7.0 and 8.0
```

With Docker, they start real servers: one alone with users and TLS, two replica sets, one of whose primaries is stopped, and a sharded cluster. Without Docker a pretend server, written in BinX, runs every line of the package by itself.

[interop](interop) runs MongoDB's own [specification tests](https://github.com/mongodb/specifications) against real servers. Their licence isn't this package's, so they aren't in the repository: `SPECS` says where a copy is.

## License

[Apache-2.0](LICENSE)
