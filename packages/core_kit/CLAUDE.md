# core_kit

A package of Core's repository that wires the auth micro app into a host's Core configuration: `.withAuth()`. Hosts that need sign-in depend on it in place of Core.

## Public API documentation (required)

Every exported declaration has a proper dartdoc comment, updated in the same change as the code. Follow the shape in the container repository's `CLAUDE.md` ("Public API documentation"):

- **Types**: a role-noun summary, then "Use this when…", "This is **not**…", "Built-in: …", any rules, and a "Usage from a host:" label directly above a ` ```dart ` block.
- **Constructors**: "Creates a/an <thing>.", then `Parameters:` with `* [name] - Description` lines.
- **Methods**: a third-person verb summary, `Parameters:`, then what they return and how they fail.
- Use `[links]`, with `/// @docImport` where needed. No `@param` tags and no spec IDs. `public_member_api_docs`, `comment_references`, and `dart doc --dry-run` must stay at 0 issues.

## Other conventions

- Runtime dependencies are only `flutter`, `core` by the path `../..`, and `auth_microapp` by its git tag (`test/architecture/dependency_rules_test.dart`).
- `core_kit` only wires. The session rules stay in the auth micro app, and Core never imports the auth micro app or this package.
- It has no interceptor of its own: `.withAuth()` lists `AuthMicroApp.apiCallInterceptor` last, as it is. `CoreKitAuthLifecycleWatcher` is internal.
- Error types are named `…Exception` and live in `lib/src/exceptions/`. Use "type", not "kind", and "exception", never "failure". Scope names to `CoreKit…`.
- There is no example app. `test/support/sample_host_startup.dart` is the startup code a host writes, and imports only `core_kit` and the state adapter (`test/architecture/single_import_test.dart`).
- Tests are written in Gherkin notation, and start the real Core through `test/support/core_kit_test_host.dart`, with in-memory stores registered through `CoreConfiguration.overrides`. Loopback calls use Core's own `test/support/loopback_server.dart`, by relative path.
- Releases are git tags `core_kit-vX.Y.Z`. They don't change Core's version.
