# Payment Gateway Integration Guide

A guide to integrating a payment gateway with Clean Architecture, proper state handling, network resilience, and happy/sad flow coverage.

---

## 1. How to Integrate a Payment Gateway

### High-level flow (never trust the client)

```
┌─────────────┐     ┌──────────────┐     ┌─────────────┐     ┌─────────────────┐
│   App       │     │ Your Backend │     │ Payment     │     │ Bank / Card     │
│   (Flutter) │────▶│   (API)      │────▶│ Gateway     │────▶│ Network         │
└─────────────┘     └──────────────┘     └─────────────┘     └─────────────────┘
       │                     │                    │
       │ 1. Create order     │ 2. Create payment  │ 3. Charge
       │    (amount, id)     │    intent / order  │
       │ 2. Get client key   │ 3. Verify webhook  │
       │ 3. Confirm payment │ 4. Fulfill order   │
       └────────────────────┴────────────────────┴─────────────────────────────
```

- **App** never holds card numbers or secrets. It only gets a **client key** or **order id** from your backend, then opens the gateway SDK/WebView to collect payment. After the user pays, the app gets a **token / payment id** and sends it to **your backend**.
- **Your backend** creates orders, talks to the gateway server-to-server, and **verifies** success via webhooks or server-side APIs. It then updates order status and unlocks content/subscription.

### Common gateways (Flutter)

| Gateway   | Flutter / Mobile approach                    | Typical flow                          |
|----------|----------------------------------------------|----------------------------------------|
| **Razorpay** | `razorpay_flutter` SDK, Checkout / UPI/cards | Backend creates order → app opens checkout → callback → backend verify |
| **Stripe**   | `flutter_stripe` or Stripe SDK               | Backend creates PaymentIntent → app confirms with SDK → backend confirm |
| **PayPal**   | REST + WebView or Braintree SDK              | Backend creates order → app approves → backend capture |
| **PhonePe / GPay** | Deep links or WebView + your backend | Backend creates txn → app opens URL → redirect/callback → backend verify |

**Rule:** All **money-moving** and **verification** logic lives on the **backend**. The app only initiates and reports back tokens/ids.

---

## 2. Precautions

### Security

- **Never** store full card numbers, CVV, or raw card data in the app or in logs.
- **Never** put gateway **secret keys** in the app; use **publishable/client keys** only.
- Use **HTTPS only** and consider **certificate pinning** (you already have `ssl_pinning_interceptor` in `network_module`).
- Send **idempotency keys** for create-order and confirm-payment calls so retries don’t double-charge.
- Prefer **backend-generated** order/payment ids; app uses them as opaque identifiers.

### Compliance and liability

- **PCI DSS:** If you don’t store or process raw card data and use gateway’s hosted UI/SDK, you usually stay out of PCI scope for card data. Read your gateway’s docs.
- **Webhooks:** Backend must verify webhook signatures and treat **webhook as source of truth** for payment status; app state is for UX only until backend confirms.
- **Receipts / audit:** Backend should log payment ids, amounts, and status changes for disputes and support.

### Reliability

- **Idempotency:** Create order and confirm payment with the same idempotency key on retry so duplicate requests don’t create duplicate charges.
- **Timeouts:** Set sane timeouts for payment APIs; treat timeout as “unknown” and rely on **status polling or webhook** to finalize.
- **Offline:** Don’t allow “pay” if there’s no network; show a clear message and retry when connectivity returns (you have `NoConnectionFailure` and connectivity handling).

---

## 3. Do's and Don'ts

| Do | Don't |
|----|--------|
| Create order and confirm payment **via your backend** | Create charges or capture payment directly from the app with a secret key |
| Verify payment status **on the backend** (webhook or server API) | Trust only the app or only the redirect/success callback for “payment success” |
| Use **idempotency keys** for create/confirm calls | Retry create/confirm without idempotency and risk double charge |
| Model **all terminal states**: success, failed, cancelled, pending, unknown | Assume every “success” callback means money received |
| Handle **network errors** and timeouts; show retry or “check status” | Ignore timeouts and leave user wondering if payment went through |
| Show a **loading state** during payment and disable double-tap | Allow multiple simultaneous “Pay” actions |
| Persist **pending payment id** so you can poll or resume after crash | Lose the payment id on process kill and never reconcile |
| Log **non-sensitive** data (order id, payment id, status) for support | Log card numbers, CVV, or full tokens |
| Use **gateway’s hosted UI or official SDK** for card entry | Build your own card form unless you’re PCI compliant |

---

## 4. Architecture (Clean Architecture + Happy/Sad Flows)

Payment is a **feature** like your breathing feature: **domain** (entities, repo interface, use case) → **data** (repository impl, DTOs, remote) → **presentation** (Bloc + UI). The presentation layer handles **state** and **all flows** (happy, sad, network failure).

### 4.1 Layer structure

```
lib/features/payment/
├── domain/
│   ├── entities/
│   │   ├── payment_intent.dart      # order id, amount, currency, status
│   │   └── payment_result.dart     # success/failure + payment id, message
│   ├── repositories/
│   │   └── payment_repository.dart # abstract interface
│   └── usecases/
│       ├── create_payment_use_case.dart
│       └── confirm_payment_use_case.dart
├── data/
│   ├── datasources/
│   │   └── payment_remote_datasource.dart  # uses DioClient, calls your backend
│   ├── models/
│   │   └── payment_intent_model.dart       # fromJson / toJson
│   ├── repositories/
│   │   └── payment_repository_impl.dart
│   └── failures/
│       └── payment_failure.dart            # extend core Failure
└── presentation/
    ├── blocs/
    │   ├── payment_bloc.dart
    │   ├── payment_event.dart
    │   └── payment_state.dart
    ├── screens/
    │   └── payment_screen.dart
    └── widgets/
        └── ...
```

### 4.2 Domain

**Entities:** Pure Dart; no Flutter, no Dio.

```dart
// domain/entities/payment_intent.dart
class PaymentIntent {
  final String orderId;
  final String clientSecret; // or gateway client key / order id for SDK
  final int amountInPaise;
  final String currency;
  const PaymentIntent({...});
}

// domain/entities/payment_result.dart
enum PaymentStatus { success, failed, cancelled, pending, unknown }

class PaymentResult {
  final PaymentStatus status;
  final String? paymentId;
  final String? message;
  const PaymentResult({...});
}
```

**Repository interface (contract):**

```dart
// domain/repositories/payment_repository.dart
abstract class PaymentRepository {
  Future<Either<Failure, PaymentIntent>> createOrder({
    required int amountInPaise,
    required String currency,
    required String idempotencyKey,
  });
  Future<Either<Failure, PaymentResult>> confirmPayment({
    required String orderId,
    required String gatewayPaymentId,
    required String idempotencyKey,
  });
}
```

**Use cases:** One action each; they call the repository and map `Failure` to `Left`, success to `Right`. No UI, no Dio.

```dart
// domain/usecases/create_payment_use_case.dart
class CreatePaymentUseCase {
  final PaymentRepository repo;
  CreatePaymentUseCase(this.repo);
  Future<Either<Failure, PaymentIntent>> call({...}) => repo.createOrder(...);
}
```

### 4.3 Data

- **Remote datasource:** Uses `DioClient` (from your `ServiceLocator` / `network_module`) to call **your backend** (e.g. `POST /orders`, `POST /orders/:id/confirm`). Catches DioException and maps to **exceptions** (e.g. `NetworkException`, `ServerException`).
- **Repository impl:** Calls datasource, maps exceptions to your existing **Failure** types (`NetworkFailure`, `ServerFailure`, `TimeoutFailure`, `NoConnectionFailure`) and any **PaymentFailure** (e.g. gateway declined, invalid order). Returns `Either<Failure, T>`.
- **Idempotency:** Generate a UUID per “payment session” in the app (or let backend return one), send it on create and confirm so backend can dedupe.

### 4.4 Presentation: state and all flows

**State** should represent every outcome so the UI can show the right screen and messages.

```dart
// presentation/blocs/payment_state.dart
enum PaymentFlowStatus {
  initial,           // form visible, no request yet
  creatingOrder,     // create order in progress
  orderCreated,      // order ready, open gateway UI
  paying,            // user in gateway / SDK flow
  confirming,        // sending confirm to backend
  success,           // backend confirmed
  failure,           // known failure (e.g. declined, invalid)
  networkError,      // no connection, timeout, 5xx
  cancelled,         // user cancelled
  unknown,           // e.g. timeout on confirm; need to “check status”
}

class PaymentState {
  final PaymentFlowStatus status;
  final PaymentIntent? intent;
  final PaymentResult? result;
  final Failure? failure;      // for message and retry
  final String? idempotencyKey;
  // ...
}
```

**Events:** User actions and “resume” from persistence.

```dart
// payment_event.dart
sealed class PaymentEvent {}
class PaymentStarted extends PaymentEvent {
  final int amountInPaise;
  final String currency;
}
class PaymentGatewayCompleted extends PaymentEvent {
  final String orderId;
  final String gatewayPaymentId; // from SDK callback
}
class PaymentCancelled extends PaymentEvent {}
class PaymentRetried extends PaymentEvent {}
class PaymentStatusChecked extends PaymentEvent {} // for “unknown” recovery
```

**Bloc:** Single place that calls use cases and drives state.

- On `PaymentStarted`: set `creatingOrder` → call `CreatePaymentUseCase` → on success emit `orderCreated` (store intent + idempotency key), then UI opens gateway.
- On `PaymentGatewayCompleted`: set `confirming` → call `ConfirmPaymentUseCase` → on success emit `success` with result; on failure emit `failure` or `networkError` with the `Failure`.
- On network/Timeout/NoConnection: emit `networkError` and keep intent + idempotency so user can **retry** without creating a new order (if backend supports idempotent confirm).
- On user cancel: emit `cancelled`.
- On confirm timeout: emit `unknown` and optionally offer “Check payment status” (poll backend or open order history).

**UI:** Renders from state only.

- `initial` / `creatingOrder` / `paying` / `confirming`: show loader, disable “Pay” / “Confirm”.
- `orderCreated`: open gateway (SDK/WebView).
- `success`: thank-you screen or navigate away.
- `failure`: show `failure.message`, retry or change payment method.
- `networkError`: show “No connection” or “Request failed”, retry button.
- `cancelled`: back to form or previous screen.
- `unknown`: “Payment may still be processing. Check your orders or try again later” + “Check status” if you have polling.

This gives you **happy path** (order → pay → confirm → success), **sad path** (declined, invalid, cancelled), and **resilience** (network errors, timeouts, retries, idempotency).

### 4.5 Dependency injection

Register in your `ServiceLocator` (or feature DI):

- `PaymentRemoteDatasource(DioClient)`
- `PaymentRepositoryImpl(datasource)` as `PaymentRepository`
- `CreatePaymentUseCase(repo)`, `ConfirmPaymentUseCase(repo)`
- `PaymentBloc(createUseCase, confirmUseCase)`

Use the same `DioClient` and config (connectivity, retry, timeouts) you already have so payment calls benefit from the same network behaviour.

### 4.6 Flow summary

1. User taps “Pay” → Bloc emits `creatingOrder`, calls `CreatePaymentUseCase`.
2. Backend returns order + client secret/key → Bloc emits `orderCreated`; UI opens gateway.
3. User pays in gateway → SDK callback with `gatewayPaymentId` → Bloc emits `confirming`, calls `ConfirmPaymentUseCase(orderId, gatewayPaymentId, idempotencyKey)`.
4. Backend verifies with gateway and returns success → Bloc emits `success` → UI shows success.
5. If create or confirm fails (network, timeout, 5xx): Bloc emits `networkError` or `unknown`, keeps state for retry; UI shows error and retry/check-status.
6. If gateway or backend returns “declined” or “invalid”: Bloc emits `failure` with message; UI shows message and optional retry.

---

## 5. Checklist before going live

- [ ] No secret keys in the app; only client/publishable keys.
- [ ] Create order and confirm payment only via your backend; backend verifies with gateway.
- [ ] Webhook implemented and signature-verified; order status updated from webhook.
- [ ] Idempotency keys used for create and confirm; retries tested.
- [ ] All states (success, failure, networkError, cancelled, unknown) handled in UI.
- [ ] Double-tap / double-submit prevented; loading state during all async steps.
- [ ] Timeout and no-network handled; user can retry or check status.
- [ ] No card data or sensitive tokens in logs; only order id / payment id for support.
- [ ] Certificate pinning and HTTPS for payment-related endpoints (optional but recommended).

This architecture keeps payment logic testable (mock repository), keeps gateway and network behind abstractions, and ensures both happy and sad flows—including network failures—are handled with clear, predictable state.
