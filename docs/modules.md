# Plug-and-Play Modules in newu_health

## What is a module?

A **module** is a **local Dart package** living under `packages/` in the same repo. It has its own `pubspec.yaml`, `lib/`, and optionally `test/`. The app depends on it via a **path dependency**; the module does **not** depend on the app.

## Dependency rule

- **App → Module.** The app’s `pubspec.yaml` lists the module (e.g. `network_module: path: packages/network_module`).
- **Module never → App.** The module must not import `package:newu_health/...`. It may only depend on the Dart SDK, Flutter (if needed), and pub packages (e.g. `dio`, `connectivity_plus`). This keeps the module reusable and testable in isolation.

## How to plug in a module

1. **Add the path dependency** in the app’s `pubspec.yaml`:
   ```yaml
   dependencies:
     network_module:
       path: packages/network_module
   ```
2. Run **`flutter pub get`** from the repo root.
3. **Register in one place** (e.g. `ServiceLocator.init()`): import the module’s barrel file, build the module’s config, and create the client/facade via the module’s public API (e.g. `NetworkModule.create(config)`).
4. The rest of the app uses the client via **DI** (e.g. `ServiceLocator.instance.dioClient`). Only the registration code and, if needed, a small number of call sites use `package:network_module/...` imports.

## How to add another module

Repeat the same pattern:

1. Create `packages/<module_name>/` with its own `pubspec.yaml` (name, SDK, dependencies; **no** dependency on the app).
2. Implement the module under `lib/src/` and expose a **small public API** via a barrel file `lib/<module_name>.dart` (e.g. a config class and a factory like `XxxModule.create(config)`).
3. In the app’s `pubspec.yaml`, add `module_name: path: packages/<module_name>`.
4. In `ServiceLocator` (or a single “module registry”), build the config and call the module’s create/factory once at startup.
5. Use the module’s types only where needed; prefer accessing functionality via DI so the rest of the app stays agnostic.

## Network module

The **network_module** provides a configurable HTTP client (Dio) with nine interceptors:

1. **Request interceptor** — hook for outgoing requests (e.g. add headers).
2. **Response interceptor** — hook for incoming responses (e.g. transform).
3. **Authentication interceptor** — adds `Authorization` from a token provider in config.
4. **Logging interceptor** — logs request/response using a logger from config.
5. **Retry interceptor** — retries on timeouts and 5xx with configurable backoff.
6. **Network caching interceptor** — in-memory cache by method+URL with TTL.
7. **Error handling interceptor** — invokes config error callback for Dio errors.
8. **SSL pinning** — placeholder for certificate/public-key pinning via Dio adapter.
9. **Internet connection interceptor** — fails request when device is offline (connectivity_plus).

All are configurable via `NetworkModuleConfig`; the app passes config when creating the client in `ServiceLocator`. The module does not depend on the app.

---

## Interview cheat sheet

- **What:** A network module implemented as a local Dart package with a Dio client and nine interceptors (request, response, auth, logging, retry, cache, error handling, SSL pinning, connectivity). The app sees only a config type and a client created via `NetworkModule.create(config)`.

- **Why:** To keep the monolith maintainable (network logic in one package with a small public API), to make the client testable in isolation, and to have a single plug point (path dependency + one init in ServiceLocator).

- **How:** The app adds `network_module: path: packages/network_module` and in `ServiceLocator.init()` builds a `NetworkModuleConfig` (baseUrl, logger, enable flags, etc.) and sets `dioClient = NetworkModule.create(config)`. The rest of the app uses `ServiceLocator.instance.dioClient` as before.

- **Dependency rule:** The app depends on the module; the module never depends on the app, so it stays reusable and testable without the host app.
