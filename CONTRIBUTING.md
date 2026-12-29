# Contributing to mongodb

Thanks for helping! mongodb is BinX's MongoDB driver.

## Reporting a problem or an idea

Questions and open-ended ideas go to the [discussions board](https://github.com/orgs/binx-lang/discussions), shared by every BinX repository. For a bug or a concrete change, use the issue forms: they ask for what's needed to act on it (the smallest example, `binx --version`, your system). Search the issues first; it may already be there. A security problem goes to GitHub's private [Report a vulnerability](https://github.com/binx-packages/mongodb/security/advisories/new) form, never a public issue.

## Where things are

`mongodb.bx` is only the door: the `export` lines of what people use, and the marks (`#[Document]`, `#[Field]`...). The code is in the folders:

- `bson/`: values, documents, reading and writing bytes, Extended JSON.
- `documents/`: how a `#[Document]` type is read and written.
- `asking/`: filters, changes, pipelines and expressions.
- `collections/`: what a client, a database and a collection can do. `places.bx` says where an operation runs and how.
- `running/`: how one operation runs: which server, which connection, second tries, sessions and transactions. Every command goes through `Engine.run`.
- `topology/`: what is known of the servers, who follows them, and their pools.
- `connection/`: addresses and settings, messages, one connection.
- `login/`: every way to log in.
- `gridfs/`: files.

An operator that has no function yet goes in `asking/`, beside its neighbours. A type people get back needs its name in the door. A name in a filter or a change is text of the program; a value is always a value, and a test in `tests/asking_test.bx` shows it.

## Tests

`./test.sh` starts MongoDB in Docker and runs everything. A pretend server, in `tests/pretend.bx`, does what a real one can't be made to do: `start(fn(d) => ...)` answers each command with an `Act`. It must be enough for every line, because the tests also run where there's no Docker: `MONGODB_SERVERS=no ./test.sh`.

`interop/` runs MongoDB's own specification tests. Their licence doesn't allow a copy in this repository, so take one beside it:

```sh
git clone --depth 1 https://github.com/mongodb/specifications ../specifications
SPECS=../specifications/source binx test interop/corpus_test.bx interop/rules_test.bx
```

`interop/unified_test.bx` also needs the servers of `tests/data/servers.sh`, and `MONGODB_SERVERS=yes`. What the package does in another way on purpose is listed there, each with its reason.

## Pull requests

Every change comes with a test, and `./test.sh` passes. Format with `binx fmt`, and say what changed in the README. For something about speed, `bench/run.sh` compares with Go and Rust.

For anything bigger than a fix, open an issue first. One pull request per change.

Everything else (how to behave, what makes a good change) is in the [BinX contributing guide](https://github.com/binx-lang/compiler/blob/main/CONTRIBUTING.md).

## License of contributions

This repository is licensed under the [Apache License, Version 2.0](LICENSE). By sending a pull request, you agree that your contribution is licensed the same way (section 5 of the license), including its patent grant. Only send code you wrote yourself, or code whose license allows it.
