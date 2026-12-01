# Failure and Retry Mechanism – Deep Dive

This doc explains how network failures are represented in the app (**Failure** types), how **retries** work inside the network layer, and how the two fit together end-to-end.

---

## 1. Failure hierarchy (domain of errors)

Failures are **app-level** error types. They live in `lib/core/error/failures.dart`. The UI and Bloc never see `DioException`; they only see `Failure`.

### 1.1 Base: `Failure`

```dart
abstract class Failure {
  final String message;  // User-facing or log message
  final int? code;       // HTTP status code or custom code
}
```

Every concrete failure has a **message** (for display or logging) and an optional **code** (e.g. 401, 404, 500).

### 1.2 When each failure is used

| Failure              | When to use | Typical cause |
|----------------------|------------|----------------|
| **NoConnectionFailure** | Device has no internet when the request is made. | Connectivity check failed; `DioExceptionType.connectionError` with no response. |
| **TimeoutFailure**   | Request hit connect/send/receive timeout. | `connectionTimeout`, `sendTimeout`, `receiveTimeout`. |
| **ServerFailure**    | Server returned 5xx (server error). | 500, 502, 503, 504 etc. |
| **ClientFailure**    | Server returned 4xx (client error). | 400, 401, 403, 404, 422, 429. Use `code` to branch in UI (e.g. 401 → re-login, 404 → “Not found”). |
| **NetworkFailure**   | Other network/connection issues (e.g. DNS, TLS, connection reset). | Generic `connectionError` or unknown type. |
| **CacheFailure**     | Local cache read/write failed. | Hive/disk error when using cache. |
| **UnexpectedFailure**| Anything that doesn’t fit above. | Unknown exception or null response. |

Rule: **one place** (e.g. repository or a shared mapper) turns `DioException` (or other exceptions) into exactly one of these types. The rest of the app only handles `Failure`.

---

## 2. From DioException to Failure (mapping)

The **data layer** (repository or remote datasource) catches `DioException` and converts it to `Failure`. The mapping is:

| DioException | → Failure |
|--------------|-----------|
| `type == connectionError` and no response / “no internet” message | **NoConnectionFailure** |
| `type == connectionTimeout \| sendTimeout \| receiveTimeout` | **TimeoutFailure** |
| `response?.statusCode != null && statusCode >= 500` | **ServerFailure**(message, code: statusCode) |
| `response?.statusCode != null && 400 <= statusCode < 500` | **ClientFailure**(message, code: statusCode) |
| Other `connectionError` (e.g. DNS, TLS) | **NetworkFailure**(message, code) |
| Anything else | **UnexpectedFailure**(message) |

Message for 4xx/5xx: prefer server body (e.g. `response.data['message']`) if present and safe; else fall back to `DioException.message` or a default string.

Use the shared **`mapDioExceptionToFailure(err)`** in `lib/core/error/dio_failure_mapper.dart` in every repository so behaviour is consistent.

**Example (repository or datasource):**

```dart
import 'package:newu_health/core/error/dio_failure_mapper.dart';
import 'package:newu_health/core/error/failures.dart';

// Inside your repository, after calling dioClient.get/post/...:
try {
  final response = await dioClient.get('/users/me');
  return Right(UserModel.fromJson(response.data).toEntity());
} on DioException catch (e) {
  return Left(mapDioExceptionToFailure(e));
}
```

---

## 3. Retry mechanism (inside the network layer)

Retry is implemented in **`RetryInterceptor`** in `packages/network_module`. It runs **before** the error is returned to your code; so by the time the repository sees a `DioException`, retries may already have been attempted and exhausted.

### 3.1 When we retry

`_shouldRetry(err)` is true only for:

1. **Timeouts**
   - `DioExceptionType.connectionTimeout`
   - `DioExceptionType.sendTimeout`
   - `DioExceptionType.receiveTimeout`

2. **Server errors (5xx)**
   - `response?.statusCode != null && statusCode >= 500`

So: **we retry only timeouts and 5xx.** One retry attempt = wait for backoff, then call `_dio.fetch(requestOptions)` again (same request, same body).

### 3.2 When we do NOT retry

- **4xx** (400, 401, 403, 404, 422, 429, …)  
  Retrying the same request usually doesn’t fix a bad request or auth issue. These are passed through and become **ClientFailure** in the app.

- **No connectivity** (`connectionError` from `ConnectivityInterceptor`)  
  Retrying immediately would just fail again. The user must fix connectivity; the app shows **NoConnectionFailure** and can offer “Retry” when the user taps again (new request after network is back).

- **Other connection errors** (e.g. DNS, TLS)  
  Currently not retried; they become **NetworkFailure**. You could add retry for these later if needed.

### 3.3 Backoff and max retries

- **Max retries:** `config.maxRetries` (default 3). So you get 1 original + up to 3 retries = 4 attempts total for that request.
- **Backoff:** Linear. Delay before retry `n` (1-based) is:
  - `delay = retryInitialDelay * (retryCount + 1)`
  - With default `retryInitialDelay = 1s`: 1st retry after 1s, 2nd after 2s, 3rd after 3s.
- **State:** Retry count is stored in `requestOptions.extra['retryCount']`. If the retry itself throws, that new `DioException` goes through the same interceptor again and the count is already incremented, so we don’t retry forever.

### 3.4 Interceptor order and error flow

Interceptors are added in this order (in `DioClient._buildInterceptors`):

1. Connectivity  
2. Auth  
3. Logging  
4. **Retry**  
5. Request modifier (if any)  
6. Response transformer (if any)  
7. Cache (if any)  
8. Error handling (logging/callback only)

**Request:** goes Connectivity → Auth → Logging → Retry → … → Error handling.

**When an error occurs:** Dio invokes `onError` in **reverse** order of registration. So the **Retry** interceptor sees the error after Logging (and any others in between). So:

1. Request fails (e.g. timeout or 5xx).
2. Retry’s `onError` runs. If `_shouldRetry` is true and retries left, it waits (backoff), then calls `_dio.fetch(requestOptions)` again.
3. That re-fetch goes through the **full** chain again (Connectivity, Auth, Logging, Retry, …). So connectivity is re-checked and auth re-applied on each retry.
4. If the retry succeeds, Retry calls `handler.resolve(response)` and the caller gets a success response.
5. If the retry fails again, `onError` is triggered again; Retry either retries once more (if under max) or calls `handler.next(err)` so the error continues to the next interceptor and eventually back to the caller.
6. ErrorHandling interceptor only runs a callback (e.g. logging); it doesn’t change the error. So the repository finally receives a `DioException` that may have been retried up to `maxRetries` times.

So: **retry is transparent to the repository.** The repository just catches “the” `DioException` (after all retries are done) and maps it to a **Failure**.

### 3.5 Idempotency (important for POST/PUT)

Retry repeats the **same** request (same URL, body, headers). For **non-idempotent** operations (e.g. “create order”, “charge card”), the backend must accept **idempotency keys** so that a retry doesn’t create two orders or two charges. Send a header like `Idempotency-Key: <uuid>` and have the server deduplicate by that key. Then retrying a timeout on “create order” is safe.

---

## 4. End-to-end flow (failure + retry together)

1. **App** calls repository method (e.g. `fetchUser()`).
2. **Repository** calls `dioClient.get(...)`. No try/catch yet.
3. **Dio** runs request through interceptors. **Connectivity** fails → immediate `DioException(connectionError)` → no retry (not in _shouldRetry) → error returns to repository.
4. Or: request reaches server, server returns **504**. **Retry** sees 5xx, waits 1s, retries. If second attempt returns 200, Retry resolves with response and repository gets success. If second attempt again 5xx/timeout, Retry retries again (up to max). After last failure, `DioException` is passed back.
5. **Repository** catches `DioException`, calls `FailureMapper.fromDioException(err)` and gets a `Failure` (e.g. `ServerFailure` or `TimeoutFailure`).
6. Repository returns `Left(failure)` (or equivalent) to the **use case**.
7. **Bloc** receives `Left(failure)`, emits state like `Error(failure)`.
8. **UI** shows `failure.message` and a “Retry” button that dispatches the same load event again (new request; if retry was already exhausted, this is a **user-initiated** retry).

So:

- **Automatic retry** = inside Dio (timeouts and 5xx only), transparent to app.
- **User-initiated retry** = user taps “Retry”; Bloc calls use case again; new request; may succeed if network is back or server is healthy.

---

## 5. Optional extensions

- **429 (Too Many Requests):** You could treat 429 as retriable in `RetryInterceptor` (e.g. respect `Retry-After` header or use backoff) and still map 429 to **ClientFailure** when retries are exhausted, so the UI can show “Rate limited”.
- **408 (Request Timeout):** Some backends return 408. You could add `statusCode == 408` to `_shouldRetry` so it’s retried like a client-side timeout.
- **Exponential backoff:** Replace `retryInitialDelay * (retryCount + 1)` with e.g. `retryInitialDelay * pow(2, retryCount)` for exponential backoff (configurable in `NetworkModuleConfig` if needed).

---

## 6. Summary

| Topic | Behaviour |
|-------|-----------|
| **Failures** | App uses only `Failure` subtypes; message + optional code. |
| **Mapping** | Data layer maps `DioException` → `Failure` once (e.g. via `FailureMapper.fromDioException`). |
| **Retry** | Only timeouts and 5xx; linear backoff; max retries configurable; no retry for 4xx or no-connection. |
| **Flow** | Request → (optional retries inside Dio) → repository gets success or `DioException` → map to `Failure` → Bloc → UI; user can tap Retry for a new request. |
| **Safety** | Use idempotency keys for non-idempotent APIs so retries don’t duplicate side effects. |

Using a single mapper and this retry policy keeps behaviour consistent and predictable across the app.
