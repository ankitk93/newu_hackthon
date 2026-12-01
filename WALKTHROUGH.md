# NewU Health — Complete Codebase Walkthrough

This document is an exhaustive, line-by-line technical walkthrough of the **NewU Health** breathing exercise app built with Flutter and BLoC. It is designed to be read (or presented) top-to-bottom as a guided tour through every file, every widget tree, every animation formula, every state transition, and every data flow triggered by every button on every screen.

---

## Table of Contents

1. [Project Architecture Overview](#1-project-architecture-overview)
2. [App Boot Sequence](#2-app-boot-sequence)
3. [Theme System](#3-theme-system)
4. [Core Infrastructure](#4-core-infrastructure)
5. [Domain Entities](#5-domain-entities)
6. [Setup Screen — Section-by-Section](#6-setup-screen--section-by-section)
7. [Setup Screen State Management](#7-setup-screen-state-management)
8. [Breathing Screen — Section-by-Section](#8-breathing-screen--section-by-section)
9. [The Breathing Bubble — Animation Deep Dive](#9-the-breathing-bubble--animation-deep-dive)
10. [Session State Management — Timer & Phase Machine](#10-session-state-management--timer--phase-machine)
11. [Finish Screen — Section-by-Section](#11-finish-screen--section-by-section)
12. [Reusable Widgets Deep Dive](#12-reusable-widgets-deep-dive)
13. [Complete Navigation & Data Flow Map](#13-complete-navigation--data-flow-map)

---

## 1. Project Architecture Overview

### 1.1 Directory Tree

```
lib/
├── main.dart                          # Entry point — bindings, service init, runApp
├── app.dart                           # Root widget — ThemeCubit provider, MaterialApp, route table
│
├── core/
│   ├── di/
│   │   └── service_locator.dart       # Singleton that initializes Hive, SharedPreferences, Dio
│   │
│   ├── error/
│   │   ├── exceptions.dart            # Exception hierarchy (AppException, NoInternet, Server, Timeout, Cache)
│   │   └── failures.dart              # Failure hierarchy (mirrors exceptions for domain layer)
│   │
│   ├── local/
│   │   ├── hive_service.dart          # Hive NoSQL wrapper — user_box, cache_box, CRUD
│   │   └── preference_service.dart    # SharedPreferences wrapper — typed getters/setters, auth helpers
│   │
│   ├── network/
│   │   ├── dio_client.dart            # Configured Dio instance with interceptors, convenience HTTP methods
│   │   └── interceptors/
│   │       ├── connectivity_interceptor.dart  # Pre-flight internet check
│   │       ├── logging_interceptor.dart       # Debug logging of req/res/error
│   │       └── retry_interceptor.dart         # Linear-backoff retry on timeout/5xx
│   │
│   ├── theme/
│   │   ├── app_colors.dart            # Every hex color constant — light & dark palettes
│   │   ├── app_text_styles.dart       # Typography scale — h1..overline
│   │   ├── app_theme.dart             # ThemeData builders for light and dark
│   │   └── theme_cubit.dart           # Cubit<ThemeMode> — toggleTheme(), isDark
│   │
│   └── utils/
│       ├── app_constants.dart         # App name, version, timeout values, box/key names
│       ├── app_logger.dart            # Logger wrapper — debug/info/warning/error with tags
│       └── dotlottie_util.dart        # Extracts JSON animation bytes from .lottie ZIP archives
│
└── features/
    └── breathing/
        ├── domain/
        │   └── entities/
        │       ├── breathing_config.dart   # Session configuration — durations, rounds, sound
        │       └── breathing_phase.dart    # Enum: breatheIn/holdIn/breatheOut/holdOut + metadata
        │
        └── presentation/
            ├── blocs/
            │   ├── setup/
            │   │   ├── breathing_setup_bloc.dart    # BLoC for setup screen
            │   │   ├── breathing_setup_event.dart   # Events: SelectDuration, SelectRounds, ToggleAdvancedTiming, UpdatePhaseDuration, ToggleSound
            │   │   └── breathing_setup_state.dart   # State: config, selectedPresetDuration, isAdvancedTimingOpen
            │   │
            │   └── session/
            │       ├── breathing_session_bloc.dart   # BLoC for active session — timer, phases, audio
            │       ├── breathing_session_event.dart  # Events: StartSession, TimerTick, Pause, Resume, Cancel
            │       └── breathing_session_state.dart  # States: SessionInitial, GetReady, Breathing, SessionCompleted
            │
            ├── screens/
            │   ├── setup_screen.dart       # Configuration screen
            │   ├── breathing_screen.dart   # Active session screen (get-ready + breathing)
            │   └── finish_screen.dart      # Completion screen
            │
            └── widgets/
                ├── breathing_bubble.dart       # Animated circle that expands/contracts with breath
                ├── duration_chip.dart          # Pill-shaped selectable chip
                ├── phase_duration_control.dart # +/- stepper for individual phase durations
                └── app_primary_button.dart     # Reusable button (WIP, not yet wired into screens)
```

### 1.2 Dependency Map

Every third-party package from `pubspec.yaml` and where it is actually used:


| Package                                  | Version         | Where Used                                                                                                          | Purpose                                                        |
| ---------------------------------------- | --------------- | ------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------- |
| `flutter_bloc`                           | ^9.1.0          | `app.dart`, `setup_screen.dart`, `breathing_screen.dart`, `finish_screen.dart`, all BLoC files                      | `BlocProvider`, `BlocBuilder`, `BlocConsumer`, `Bloc`, `Cubit` |
| `bloc`                                   | ^9.0.0          | All BLoC files                                                                                                      | Base `Bloc` and `Emitter` classes                              |
| `dio`                                    | ^5.7.0          | `dio_client.dart`, all interceptors                                                                                 | HTTP client                                                    |
| `connectivity_plus`                      | ^6.1.4          | `connectivity_interceptor.dart`                                                                                     | Checks for internet before HTTP requests                       |
| `hive` / `hive_flutter`                  | ^2.2.3 / ^1.1.0 | `service_locator.dart`, `hive_service.dart`                                                                         | NoSQL local database                                           |
| `shared_preferences`                     | ^2.3.4          | `preference_service.dart`                                                                                           | Key-value local storage                                        |
| `freezed_annotation` / `json_annotation` | ^2.4.4 / ^4.9.0 | Available but not yet used in current entities                                                                      | Data class code generation annotations                         |
| `logger`                                 | ^2.5.0          | `app_logger.dart`                                                                                                   | Pretty-printed console logging                                 |
| `equatable`                              | ^2.0.7          | All events, states, and `BreathingConfig`                                                                           | Value equality for BLoC state comparisons                      |
| `lottie`                                 | ^3.3.1          | `finish_screen.dart`                                                                                                | Renders the green checkmark animation                          |
| `archive`                                | ^4.0.4          | `dotlottie_util.dart`                                                                                               | ZIP extraction to read `.lottie` files                         |
| `audioplayers`                           | ^6.1.0          | `breathing_session_bloc.dart`                                                                                       | Plays `chime.mp3` at phase/cycle boundaries                    |
| `flutter_svg`                            | ^2.2.3          | `setup_screen.dart`, `breathing_screen.dart`, `finish_screen.dart`, `duration_chip.dart`, `app_primary_button.dart` | Renders all SVG assets (clouds, icons)                         |


### 1.3 Asset Inventory

```
assets/
├── chime.mp3                                    # Gentle chime — played by BreathingSessionBloc
├── animations/
│   ├── green_check.lottie                       # Compressed Lottie animation — finish screen checkmark
│   └── green_tick.gif                           # GIF fallback (not currently referenced in code)
├── icons/
│   ├── fast_wind.svg                            # Wind icon on "Start breathing" button
│   └── icon_cross.svg                           # X icon on breathing screen top-left
└── images/
    ├── light_mode_assets/
    │   ├── icon_moon.svg                        # Moon icon — theme toggle in light mode
    │   ├── left_cloud.svg                       # Cloud positioned mid-left
    │   ├── right_cloud.svg                      # Cloud positioned top-right
    │   ├── small_clouds.svg                     # Small cloud cluster top-left
    │   ├── one_big_cloud.svg                    # Large cloud bottom-right
    │   └── two_overlapping_cloud.svg            # Overlapping clouds bottom-left
    └── dark_mode_assets/
        ├── icon_sun.svg                         # Sun icon — theme toggle in dark mode
        ├── left_cloud.svg                       # Cloud positioned mid-left (dark variant)
        ├── right_cloud.svg                      # Cloud positioned top-right (dark variant)
        ├── one_small_cloud.svg                  # Small cloud top-left (dark variant)
        ├── one_medium_cloud.svg                 # Medium cloud bottom-right (dark variant)
        ├── two_overlapping_cloud.svg            # Overlapping clouds bottom-left (dark variant)
        └── stars.svg                            # Full-screen star field overlay (dark mode only)
```

**Which screen uses which assets:**


| Asset                | Setup Screen       | Breathing Screen   | Finish Screen      |
| -------------------- | ------------------ | ------------------ | ------------------ |
| `chime.mp3`          | —                  | Yes (via BLoC)     | —                  |
| `green_check.lottie` | —                  | —                  | Yes                |
| `fast_wind.svg`      | Yes (start button) | —                  | —                  |
| `icon_cross.svg`     | —                  | Yes (close button) | —                  |
| `icon_moon.svg`      | Yes (theme toggle) | Yes (theme toggle) | Yes (theme toggle) |
| `icon_sun.svg`       | Yes (theme toggle) | Yes (theme toggle) | Yes (theme toggle) |
| All cloud SVGs       | Yes (5 clouds)     | Yes (2 clouds)     | Yes (2 clouds)     |
| `stars.svg`          | Yes (dark mode)    | Yes (dark mode)    | Yes (dark mode)    |


---

## 2. App Boot Sequence

### 2.1 main.dart — The Entry Point

```dart
// lib/main.dart
void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await ServiceLocator.instance.init();
  runApp(const NewUApp());
}
```

Three things happen in strict order:

1. `**WidgetsFlutterBinding.ensureInitialized()**` — Required before any async work (`await`) in `main()`. This initializes the Flutter engine's binding to the platform. Without this, calls to `SharedPreferences.getInstance()` or `Hive.initFlutter()` would crash because they need platform channels that aren't set up yet.
2. `**ServiceLocator.instance.init()**` — The `ServiceLocator` is a hand-rolled singleton (private constructor `ServiceLocator._()`, static `instance` field). Its `init()` method runs exactly once (guarded by `_isInitialized` flag) and does three things sequentially:
  ```dart
   // Step 1: Initialize Hive
   await Hive.initFlutter();
   hiveService = HiveService();
   await hiveService.init();   // Opens user_box and cache_box

   // Step 2: Initialize SharedPreferences
   preferenceService = PreferenceService();
   await preferenceService.init();  // Calls SharedPreferences.getInstance()

   // Step 3: Create Dio client (synchronous — no await needed)
   dioClient = DioClient();
  ```
   Each step logs via `AppLogger.info('ServiceLocator', '...')`. The services are stored as `late final` fields on the singleton, making them available app-wide via `ServiceLocator.instance.hiveService`, etc.
3. `**runApp(const NewUApp())**` — Hands control to the Flutter framework with our root widget.

### 2.2 app.dart — Root Widget & Routing

```dart
// lib/app.dart
class NewUApp extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => ThemeCubit(),
      child: BlocBuilder<ThemeCubit, ThemeMode>(
        builder: (context, themeMode) {
          return MaterialApp(
            title: 'NewU Breathing',
            debugShowCheckedModeBanner: false,
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: themeMode,
            initialRoute: '/',
            onGenerateRoute: _onGenerateRoute,
          );
        },
      ),
    );
  }
}
```

**Widget tree at the root level:**

```
BlocProvider<ThemeCubit>
  └── BlocBuilder<ThemeCubit, ThemeMode>
       └── MaterialApp
            ├── theme: AppTheme.lightTheme
            ├── darkTheme: AppTheme.darkTheme
            ├── themeMode: (from cubit state)
            └── onGenerateRoute: _onGenerateRoute
```

The `ThemeCubit` is provided at the very top of the tree. This means every screen, every widget, anywhere in the app, can call `context.read<ThemeCubit>().toggleTheme()` and the entire `MaterialApp` will rebuild with the new `themeMode`. The `BlocBuilder` sits between the provider and the `MaterialApp` so that when the cubit emits a new `ThemeMode`, only the `MaterialApp` and its descendants rebuild — not the `BlocProvider` itself.

**Route Table (`_onGenerateRoute`):**

```dart
Route<dynamic>? _onGenerateRoute(RouteSettings settings) {
  switch (settings.name) {
    case '/':
      return MaterialPageRoute(builder: (_) => const SetupScreen());
    case '/breathing':
      final config = settings.arguments as BreathingConfig;
      return MaterialPageRoute(builder: (_) => BreathingScreen(config: config));
    case '/finish':
      final config = settings.arguments as BreathingConfig;
      return MaterialPageRoute(builder: (_) => FinishScreen(config: config));
    default:
      return MaterialPageRoute(builder: (_) => const SetupScreen());
  }
}
```

Key details:

- `**/` (Setup Screen):** No arguments. This is the home screen.
- `**/breathing` (Breathing Screen):** Receives `BreathingConfig` via `settings.arguments`. The cast `as BreathingConfig` will throw a runtime error if null or wrong type — the caller is responsible for passing it.
- `**/finish` (Finish Screen):** Also receives `BreathingConfig` via arguments — this allows the "Start again" button to re-launch the session with the same configuration.
- `**default`:** Falls back to `SetupScreen` for any unknown route.

All routes use `MaterialPageRoute`, which gives the default platform-appropriate transition (slide from right on iOS, fade-up on Android).

---

## 3. Theme System

### 3.1 ThemeCubit — The Toggle Mechanism

```dart
// lib/core/theme/theme_cubit.dart
class ThemeCubit extends Cubit<ThemeMode> {
  ThemeCubit() : super(ThemeMode.light);

  void toggleTheme() {
    emit(state == ThemeMode.light ? ThemeMode.dark : ThemeMode.light);
  }

  bool get isDark => state == ThemeMode.dark;
}
```

- **Initial state:** `ThemeMode.light` — the app always starts in light mode.
- `**toggleTheme()`:** A pure toggle. If current state is `light`, emit `dark`. If `dark`, emit `light`. There is no persistence — the theme resets to light on app restart. (The `PreferenceService` exists and could persist this, but no wiring has been added yet.)
- `**isDark` getter:** Convenience for BLoC-level checks, though screens predominantly use `Theme.of(context).brightness == Brightness.dark` instead.

### 3.2 AppColors — The Complete Color Palette

Every color in the app lives in `AppColors` as a static constant. Here is the full inventory organized by usage:

**Background Gradients (screen backgrounds):**


| Constant             | Hex       | Usage                            |
| -------------------- | --------- | -------------------------------- |
| `backgroundLight`    | `#E8D7F1` | Light mode gradient start (top)  |
| `backgroundLightEnd` | `#F5E0D0` | Light mode gradient end (bottom) |
| `backgroundDark`     | `#1A1128` | Dark mode gradient start (top)   |
| `backgroundDarkEnd`  | `#2D1B4E` | Dark mode gradient end (bottom)  |


Every screen's body is a `Container` with:

```dart
gradient: LinearGradient(
  begin: Alignment.topCenter,
  end: Alignment.bottomCenter,
  colors: isDark
      ? [AppColors.backgroundDark, AppColors.backgroundDarkEnd]
      : [AppColors.backgroundLight, AppColors.backgroundLightEnd],
)
```

**Brand Gradient (progress bar fill on breathing screen, "Start again" button on finish screen):**


| Constant        | Hex                     |
| --------------- | ----------------------- |
| `gradientStart` | `#FF8A00` (orange)      |
| `gradientEnd`   | `#6C0862` (deep purple) |


**Text Colors:**


| Constant            | Hex       | Mode  |
| ------------------- | --------- | ----- |
| `textPrimary`       | `#141414` | Light |
| `textSecondary`     | `#737373` | Light |
| `textPrimaryDark`   | `#FFFFFF` | Dark  |
| `textSecondaryDark` | `#D4D4D4` | Dark  |


**Chip Colors (DurationChip widget):**


| State          | Property   | Light     | Dark      |
| -------------- | ---------- | --------- | --------- |
| **Selected**   | Background | `#FFF8F0` | `#3D2E1A` |
| **Selected**   | Border     | `#E47B00` | `#E47B00` |
| **Selected**   | Text       | `#E47B00` | `#E47B00` |
| **Unselected** | Background | `#F7F7F7` | `#141414` |
| **Unselected** | Border     | `#F5F5F5` | `#292929` |
| **Unselected** | Text       | `#737373` | `#D4D4D4` |


Notice that selected border and text are the same orange `#E47B00` in both modes — this is the brand accent for active selections.

**Phase Duration Control Colors (PhaseDurationControl widget):**


| Property                 | Light                            | Dark                                           |
| ------------------------ | -------------------------------- | ---------------------------------------------- |
| Control row background   | `#F5F5F5` (`controlBgLight`)     | `#141414` (`chipUnSelectedBgDark`)             |
| Circle button background | `#FFFFFF` (`controlButtonLight`) | `rgba(255,255,255,0.15)` (`controlButtonDark`) |
| Icon color               | `#141414` (`controlIconLight`)   | `#FFFFFF` (`controlIconDark`)                  |


**Card Colors:**


| Mode  | Value                               |
| ----- | ----------------------------------- |
| Light | `#FFFFFF` solid                     |
| Dark  | `rgba(255,255,255,0.08)` (8% white) |


**Button Colors:**


| Constant             | Hex       | Usage                                                                     |
| -------------------- | --------- | ------------------------------------------------------------------------- |
| `buttonBgColorLight` | `#630068` | Start button bg (light), sound switch track (light)                       |
| `buttonBgColorDark`  | `#823386` | Start button bg (dark), sound switch track (dark), pause button bg (dark) |
| `crossIconBg`        | `#EFE6F0` | Cross button container bg (light), pause button bg (light)                |


**Bubble & Icon Colors:**


| Constant              | Hex       | Usage                                                                       |
| --------------------- | --------- | --------------------------------------------------------------------------- |
| `bubbleBgDark`        | `#383840` | Breathing bubble background in dark mode                                    |
| `iconContainerBgDark` | `#28002A` | Cross icon container bg in dark mode, pause button text color in light mode |
| `crossIconColorDark`  | `#A3A3A3` | Phase subtitle text in dark mode on breathing screen                        |


### 3.3 AppTheme — ThemeData Builders

Both `lightTheme` and `darkTheme` are built with `ThemeData` using Material 3 (`useMaterial3: true`).

**Light theme specifics:**

```dart
ThemeData(
  useMaterial3: true,
  brightness: Brightness.light,
  colorScheme: ColorScheme.fromSeed(seedColor: AppColors.accent, brightness: Brightness.light),
  scaffoldBackgroundColor: AppColors.backgroundLight,  // #E8D7F1
  appBarTheme: AppBarTheme(elevation: 0, centerTitle: true, backgroundColor: Colors.transparent,
                            foregroundColor: AppColors.textPrimary),
  elevatedButtonTheme: // accent bg, white fg, 24h/14v padding, 12 borderRadius
  cardTheme: // elevation 0, 16 borderRadius, white color
  inputDecorationTheme: // 12 borderRadius, 16h/14v contentPadding
)
```

**Dark theme specifics:**

```dart
ThemeData(
  useMaterial3: true,
  brightness: Brightness.dark,
  colorScheme: ColorScheme.fromSeed(seedColor: AppColors.accent, brightness: Brightness.dark),
  scaffoldBackgroundColor: AppColors.backgroundDark,   // #1A1128
  appBarTheme: AppBarTheme(elevation: 0, centerTitle: true, backgroundColor: Colors.transparent),
  // Same button and card themes as light (accent bg, 12 borderRadius, etc.)
)
```

Note: The screens do **not** use the `scaffoldBackgroundColor` from the theme. Every screen overrides the scaffold body with its own gradient `Container`. The theme's scaffold color is set but effectively invisible.

### 3.4 AppTextStyles — Typography Scale

```
h1:        28px, bold, letterSpacing: -0.5
h2:        24px, bold, letterSpacing: -0.3
h3:        20px, w600
subtitle1: 16px, w600
subtitle2: 14px, w500
body1:     16px, normal, lineHeight: 1.5
body2:     14px, normal, lineHeight: 1.5
caption:   12px, normal, color: #6B7280
button:    16px, w600, letterSpacing: 0.5
overline:  10px, w500, letterSpacing: 1.5
```

These are defined as static constants but are **mostly not used directly** by the screens. The screens inline their own `TextStyle` with specific font sizes and weights. The `AppTextStyles.button` is referenced in `AppTheme` for the elevated button theme, and the constants serve as a reference palette that could be adopted for consistency.

### 3.5 How Screens Consume the Theme

Every screen follows the same pattern at the top of its `build()` method:

```dart
final isDark = Theme.of(context).brightness == Brightness.dark;
```

This single boolean then drives every conditional in the screen:

- Background gradient colors
- Text colors
- Card background and shadow
- Chip colors
- Button colors
- Which SVG assets to load (light vs dark cloud variants)
- Whether to show the stars overlay

The theme toggle icon itself also depends on `isDark`:

```dart
SvgPicture.asset(
  isDark
      ? 'assets/images/dark_mode_assets/icon_sun.svg'    // Show sun in dark mode (to switch to light)
      : 'assets/images/light_mode_assets/icon_moon.svg', // Show moon in light mode (to switch to dark)
)
```

---

## 4. Core Infrastructure

### 4.1 DioClient — HTTP Client Configuration

```dart
// lib/core/network/dio_client.dart
DioClient({String? baseUrl}) {
  _dio = Dio(BaseOptions(
    baseUrl: baseUrl ?? '',
    connectTimeout: Duration(seconds: 30),
    receiveTimeout: Duration(seconds: 30),
    sendTimeout: Duration(seconds: 30),
    headers: {'Content-Type': 'application/json', 'Accept': 'application/json'},
  ));

  _dio.interceptors.addAll([
    ConnectivityInterceptor(),  // 1st: Check internet before request leaves
    RetryInterceptor(dio: _dio), // 2nd: Retry on failure
    LoggingInterceptor(),        // 3rd: Log everything
  ]);
}
```

**Interceptor execution order matters.** The interceptors form a pipeline:

```
Request flow:  ConnectivityInterceptor → RetryInterceptor → LoggingInterceptor → Server
Response flow: Server → LoggingInterceptor → RetryInterceptor → ConnectivityInterceptor
Error flow:    ConnectivityInterceptor.reject → RetryInterceptor.onError → LoggingInterceptor.onError
```

On the request path, `ConnectivityInterceptor` runs first — if there's no internet, it rejects the request immediately and no retry or logging happens. On the error path, `RetryInterceptor` gets the error first and may retry, and `LoggingInterceptor` logs whatever final error remains.

The client also exposes runtime configuration:

- `updateBaseUrl(String)` — change API base URL after login
- `setAuthToken(String)` / `clearAuthToken()` — add/remove Bearer token
- Convenience methods: `get`, `post`, `put`, `delete` that delegate to `_dio`

### 4.2 ConnectivityInterceptor

```dart
@override
Future<void> onRequest(RequestOptions options, RequestInterceptorHandler handler) async {
  final connectivityResult = await _connectivity.checkConnectivity();
  if (connectivityResult.contains(ConnectivityResult.none)) {
    return handler.reject(DioException(
      requestOptions: options,
      type: DioExceptionType.connectionError,
      message: 'No internet connection. Please check your network settings.',
    ));
  }
  return handler.next(options);
}
```

Only hooks into `onRequest` (not `onResponse` or `onError`). It calls `Connectivity().checkConnectivity()` which returns a `List<ConnectivityResult>`. If the list contains `ConnectivityResult.none`, the request is rejected immediately without ever touching the network. Otherwise, it calls `handler.next(options)` to pass the request to the next interceptor.

### 4.3 RetryInterceptor — Linear Backoff

```dart
RetryInterceptor({required this.dio, this.maxRetries = 3, this.initialDelay = Duration(seconds: 1)});
```

Only hooks into `onError`. The retry logic:

1. **Should retry?** — Yes if the error is a connection timeout, receive timeout, send timeout, or a 5xx server error. No for 4xx client errors, cancellations, or other types.
2. **Retry count** — Stored in `err.requestOptions.extra['retryCount']`. Starts at 0 (first try), increments with each retry.
3. **Delay calculation** — `initialDelay * (retryCount + 1)`. This is **linear** backoff, not exponential:
  - 1st retry: 1s delay
  - 2nd retry: 2s delay
  - 3rd retry: 3s delay
4. **Retry execution** — `await Future.delayed(delay)`, then `dio.fetch(err.requestOptions)`. If the retry succeeds, `handler.resolve(response)`. If it fails again, `handler.next(e)` passes the new error back through the pipeline.
5. **Max retries exhausted** — Logs the final failure and calls `handler.next(err)`.

### 4.4 LoggingInterceptor

Three hooks, all using `AppLogger`:

- `onRequest`: `→ GET /api/endpoint` (debug level)
- `onResponse`: `← 200 GET /api/endpoint` (debug level)
- `onError`: `✗ 500 GET /api/endpoint` (error level, includes error message)

### 4.5 HiveService — NoSQL Local Database

Opens two boxes at initialization:

- `**user_box`** — For user profile data, preferences, etc.
- `**cache_box**` — For cached API responses, temporary data

Methods: `saveUserData(key, value)`, `getUserData(key)`, `deleteUserData(key)`, `saveToCache(key, value)`, `getFromCache(key)`, `clearCache()`, `openBox<T>(name)` for feature-specific boxes, `closeAll()`.

No Hive type adapters are registered yet (the comment `// Register adapters here as needed` is in the code). The boxes store `dynamic` values.

### 4.6 PreferenceService — Key-Value Storage

A typed wrapper around `SharedPreferences`:

- Type-safe getters/setters for `String`, `int`, `bool`, `double`, `List<String>`
- Pre-defined key constants: `keyAccessToken`, `keyRefreshToken`, `keyIsLoggedIn`, `keyUserId`, `keyUserName`, `keyOnboardingComplete`
- Auth helpers: `saveAuthTokens(accessToken, refreshToken)` sets both tokens and `isLoggedIn = true`; `accessToken`, `refreshToken`, `isLoggedIn` getters
- `remove(key)` and `clearAll()` for cleanup

### 4.7 Error Hierarchy

Two parallel hierarchies — exceptions for the data layer, failures for the domain layer:

```
AppException (implements Exception)
├── NoInternetException      message: "No internet connection"
├── ServerException          message: custom, code: optional
├── TimeoutException         message: "Request timed out"
└── CacheException           message: custom

Failure (abstract)
├── NetworkFailure           message: custom, code: optional
├── NoConnectionFailure      message: "No internet connection. Please check your network."
├── ServerFailure            message: custom, code: optional
├── TimeoutFailure           message: "Request timed out. Please try again."
├── CacheFailure             message: custom
└── UnexpectedFailure        message: custom or "An unexpected error occurred."
```

The idea: repositories catch `AppException` subclasses and convert them to `Failure` subclasses. This keeps the domain layer free of implementation details. (No repositories are implemented yet in the current codebase.)

### 4.8 AppLogger

```dart
static final Logger _logger = Logger(
  printer: PrettyPrinter(
    methodCount: 0,          // Don't show calling method in stack trace
    errorMethodCount: 5,     // Show 5 methods in stack trace for errors
    lineLength: 80,
    colors: true,
    printEmojis: true,
    dateTimeFormat: DateTimeFormat.onlyTimeAndSinceStart,
  ),
);
```

Four static methods, all taking a `tag` and `message`:

- `debug(tag, message)` → `_logger.d`
- `info(tag, message)` → `_logger.i`
- `warning(tag, message)` → `_logger.w`
- `error(tag, message, [error, stackTrace])` → `_logger.e`

Used throughout `ServiceLocator`, `HiveService`, `PreferenceService`, and all interceptors.

### 4.9 dotlottie_util — Extracting Animations from .lottie Files

The `.lottie` format is a ZIP archive containing one or more JSON animation files plus a `manifest.json`. The standard `dotlottie_loader` package has a known race condition, so this utility does the extraction manually:

```dart
Future<Uint8List> loadDotLottieAsset(String assetPath) async {
  final data = await rootBundle.load(assetPath);        // Load raw bytes from Flutter assets
  final bytes = data.buffer.asUint8List();
  final archive = ZipDecoder().decodeBytes(bytes);       // Decode the ZIP

  // Priority 1: Look for files in the animations/ folder
  for (final file in archive) {
    if (file.name.startsWith('animations/') && file.name.endsWith('.json')) {
      return Uint8List.fromList(file.content);
    }
  }

  // Priority 2: Any .json file that isn't manifest.json
  for (final file in archive) {
    if (file.name.endsWith('.json') && file.name != 'manifest.json') {
      return Uint8List.fromList(file.content);
    }
  }

  throw Exception('No animation found in dotLottie asset: $assetPath');
}
```

This returns raw `Uint8List` bytes that can be passed to `Lottie.memory()`.

---

## 5. Domain Entities

### 5.1 BreathingConfig — Session Configuration

```dart
class BreathingConfig extends Equatable {
  final int breatheInDuration;   // Default: 4 seconds
  final int holdInDuration;      // Default: 4 seconds
  final int breatheOutDuration;  // Default: 4 seconds
  final int holdOutDuration;     // Default: 4 seconds
  final int rounds;              // Default: 4 cycles
  final bool soundEnabled;       // Default: true
}
```

**Computed properties:**

- `cycleDuration` = breatheInDuration + holdInDuration + breatheOutDuration + holdOutDuration
  - With defaults: 4 + 4 + 4 + 4 = **16 seconds per cycle**
- `totalDuration` = cycleDuration × rounds
  - With defaults: 16 × 4 = **64 seconds total**

`**copyWith`** — Standard immutable update pattern. Returns a new `BreathingConfig` with only the specified fields changed, others preserved.

`**Equatable` props** — All 6 fields. This means two configs with identical values are considered equal by `==`, which is critical for BLoC state change detection.

**Default configuration represents classic "Box Breathing":** 4 seconds for each of 4 phases, 4 rounds. This is also known as Navy SEAL breathing or square breathing.

### 5.2 BreathingPhase — The Four Phases

```dart
enum BreathingPhase { breatheIn, holdIn, breatheOut, holdOut }
```

The extension provides metadata for each phase:


| Phase        | `label`       | `subtitle`            | `isExpanded` | `next`       |
| ------------ | ------------- | --------------------- | ------------ | ------------ |
| `breatheIn`  | "Breathe in"  | "nice and slow"       | `true`       | `holdIn`     |
| `holdIn`     | "Hold softly" | "just be here"        | `true`       | `breatheOut` |
| `breatheOut` | "Breathe out" | "nice and slow"       | `false`      | `holdOut`    |
| `holdOut`    | "Hold gently" | "you are doing great" | `false`      | `breatheIn`  |


**The `next` getter creates a circular linked list:** breatheIn → holdIn → breatheOut → holdOut → breatheIn → ...

`**isExpanded`** indicates whether the breathing bubble should be at full size:

- `breatheIn` + `holdIn` = expanded (lungs full)
- `breatheOut` + `holdOut` = contracted (lungs empty)

This property is defined but not directly read by the bubble widget — the bubble instead uses its own scale calculation based on the phase type.

---

## 6. Setup Screen — Section-by-Section

### 6.1 Widget Tree

```
SetupScreen (StatelessWidget)
└── BlocProvider<BreathingSetupBloc>(create: BreathingSetupBloc())
    └── _SetupContent (StatelessWidget)
        └── Scaffold
            └── Container (full-screen gradient)
                └── Stack
                    ├── _clouds() — 5 Positioned SVG clouds
                    ├── [if dark] Positioned.fill stars.svg
                    └── SafeArea
                        └── Column
                            ├── Padding — theme toggle icon (top-right)
                            └── Expanded
                                └── Center
                                    └── ConstrainedBox(maxWidth: 400)
                                        └── SingleChildScrollView
                                            └── Column
                                                ├── Title text
                                                ├── Subtitle text
                                                ├── Card container
                                                │   ├── Breath duration section
                                                │   ├── Rounds section
                                                │   ├── Advanced timing section
                                                │   └── Sound toggle
                                                └── Start button
```

The `SetupScreen` itself is a thin shell that creates the `BreathingSetupBloc` and injects it. All actual UI is in `_SetupContent`.

### 6.2 Background Layer — Gradient + Clouds + Stars

The background is a `Container` filling the entire screen (`width: double.infinity, height: double.infinity`) with a `LinearGradient` from `topCenter` to `bottomCenter`. Inside is a `Stack` that layers:

**Layer 1: Clouds.** The `_clouds()` method positions 5 SVG images at fixed positions relative to screen dimensions. It uses a helper function:

```dart
double cw(double factor, double max) => (w * factor).clamp(0, max);
```

This scales the cloud width as a percentage of screen width, but clamps it to a maximum pixel value so clouds don't get absurdly large on tablets.


| Cloud        | Position                           | Size Calculation                                 | Light Asset                 | Dark Asset                  |
| ------------ | ---------------------------------- | ------------------------------------------------ | --------------------------- | --------------------------- |
| Top-left     | `left: -20, top: h × 0.05`         | `cw(0.2, 120)` = 20% of screen width, max 120px  | `small_clouds.svg`          | `one_small_cloud.svg`       |
| Top-right    | `right: -30, top: h × 0.02`        | `cw(0.3, 200)` = 30% of screen width, max 200px  | `right_cloud.svg`           | `right_cloud.svg`           |
| Mid-left     | `left: -40, top: h × 0.40`         | `cw(0.3, 200)`                                   | `left_cloud.svg`            | `left_cloud.svg`            |
| Bottom-right | `right: -20, bottom: h × 0.05`     | `cw(0.35, 240)` = 35% of screen width, max 240px | `one_big_cloud.svg`         | `one_medium_cloud.svg`      |
| Bottom-left  | `left: w × 0.05, bottom: h × 0.15` | `cw(0.2, 120)`                                   | `two_overlapping_cloud.svg` | `two_overlapping_cloud.svg` |


The negative offsets (`left: -20`, `right: -30`, `left: -40`) cause clouds to bleed off the edge of the screen, creating a more natural floating effect.

**Layer 2: Stars (dark mode only).** A full-screen `Positioned.fill` wrapping `SvgPicture.asset('stars.svg', fit: BoxFit.cover)`. This only renders when `isDark` is true.

**Layer 3: Content.** Everything wrapped in `SafeArea` to avoid notch/status bar overlap.

### 6.3 Theme Toggle Button

```dart
Padding(
  padding: EdgeInsets.symmetric(horizontal: 20, vertical: 12),
  child: Align(
    alignment: Alignment.topRight,
    child: GestureDetector(
      onTap: () => context.read<ThemeCubit>().toggleTheme(),
      child: SvgPicture.asset(
        isDark ? '.../icon_sun.svg' : '.../icon_moon.svg',
        width: 24, height: 24,
        colorFilter: ColorFilter.mode(
          isDark ? AppColors.controlButtonLight : AppColors.textPrimary,
          BlendMode.srcIn,
        ),
      ),
    ),
  ),
)
```

**Data flow on tap:**

1. `GestureDetector.onTap` fires
2. `context.read<ThemeCubit>()` retrieves the `ThemeCubit` from the ancestor `BlocProvider` in `app.dart`
3. `.toggleTheme()` is called on the cubit
4. Cubit emits `ThemeMode.dark` (if was light) or `ThemeMode.light` (if was dark)
5. The `BlocBuilder<ThemeCubit, ThemeMode>` in `app.dart` rebuilds the `MaterialApp`
6. `MaterialApp.themeMode` changes, causing all `Theme.of(context)` lookups to return the new theme
7. Every screen's `isDark` boolean flips, and every conditional color/asset swaps

The icon is 24×24 with a `ColorFilter` that recolors the SVG: white (`controlButtonLight = #FFFFFF`) in dark mode, near-black (`textPrimary = #141414`) in light mode.

### 6.4 Title and Subtitle

```dart
Text(
  'Set your breathing pace',
  style: TextStyle(
    color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimary,
    fontSize: 24, fontWeight: FontWeight.w700,
  ),
  textAlign: TextAlign.center,
),
SizedBox(height: 8),
Text(
  'A simple breathing technique to calm\nyour mind and body.',
  style: TextStyle(
    color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondary,
    fontSize: 12, height: 1.5,
  ),
  textAlign: TextAlign.center,
),
```

- Title: 24px, bold (w700), primary color
- Subtitle: 12px, normal weight, secondary color, line height 1.5, with a hard line break (`\n`) in the middle

### 6.5 The Card Container

```dart
Container(
  padding: EdgeInsets.all(20),
  decoration: BoxDecoration(
    color: isDark ? AppColors.cardDark : AppColors.cardLight,
    borderRadius: BorderRadius.circular(20),
    boxShadow: isDark ? [] : [
      BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 10, offset: Offset(0, 2)),
    ],
  ),
  child: Column(children: [
    // Breath duration section
    // Rounds section
    // Advanced timing section
    // Sound toggle
  ]),
)
```

- Light mode: solid white (`#FFFFFF`) with a subtle drop shadow (6% black, 10px blur, 2px down)
- Dark mode: 8% white (`rgba(255,255,255,0.08)`) with NO shadow
- 20px border radius, 20px internal padding

### 6.6 Breath Duration Section

**Section header:** `_title('Breath duration', isDark)` → 15px, w700, primary color. `_sub('Seconds per phase', isDark)` → 12px, normal, secondary color.

**Chips:** A `BlocBuilder<BreathingSetupBloc, BreathingSetupState>` wraps a `Row` of 4 `DurationChip` widgets.

```dart
const durations = [3, 4, 5, 10];
```

Each chip:

- **Label:** `'${d}s'` → "3s", "4s", "5s", "10s"
- **Selected state:** `s.selectedPresetDuration == d` — compares against the state's preset value
- **onTap data flow:**
  1. Tap the "5s" chip
  2. Dispatches `SelectDuration(5)` to `BreathingSetupBloc`
  3. BLoC handler sets **all four phase durations** to 5 AND sets `selectedPresetDuration` to 5
  4. New state emitted → `BlocBuilder` rebuilds → "5s" chip now shows selected style, "4s" deselects

The chips are spaced with `Expanded` wrappers and 4px horizontal padding, making them equal-width and filling the card.

### 6.7 Rounds Section

**Section header:** "Rounds" / "Full box breathing cycles"

**Chips:** Same `BlocBuilder` pattern, but with labeled round options:

```dart
const rounds = [
  {'v': 2, 'l': '2 quick'},
  {'v': 4, 'l': '4 calm'},
  {'v': 6, 'l': '6 deep'},
  {'v': 8, 'l': '8 zen'},
];
```

- **Selected state:** `s.config.rounds == (r['v'] as int)` — compares against the config's rounds value (NOT `selectedPresetDuration`)
- **onTap data flow:**
  1. Tap "6 deep"
  2. Dispatches `SelectRounds(6)` to BLoC
  3. BLoC handler updates `config.rounds` to 6
  4. New state emitted → chip "6 deep" shows selected, "4 calm" deselects

### 6.8 Advanced Timing Section

This is a collapsible panel with an animated expand/collapse:

```dart
GestureDetector(
  onTap: () => ctx.read<BreathingSetupBloc>().add(const ToggleAdvancedTiming()),
  child: Row(
    children: [
      Expanded(child: Column(children: [title, subtitle])),
      AnimatedRotation(
        turns: s.isAdvancedTimingOpen ? 0.5 : 0,
        duration: Duration(milliseconds: 200),
        child: Icon(Icons.keyboard_arrow_down, size: 24),
      ),
    ],
  ),
),
```

**Arrow animation:** `AnimatedRotation` rotates the down-arrow icon. `turns: 0` = pointing down. `turns: 0.5` = half turn = pointing up. Duration: 200ms. This gives visual feedback that the panel is open.

```dart
AnimatedSize(
  duration: Duration(milliseconds: 300),
  curve: Curves.easeInOut,
  child: s.isAdvancedTimingOpen
      ? Padding(padding: EdgeInsets.only(top: 12), child: Column(children: [
          PhaseDurationControl(label: 'Breathe in', value: s.config.breatheInDuration, ...),
          PhaseDurationControl(label: 'Hold in', value: s.config.holdInDuration, ...),
          PhaseDurationControl(label: 'Breathe out', value: s.config.breatheOutDuration, ...),
          PhaseDurationControl(label: 'Hold out', value: s.config.holdOutDuration, ...),
        ]))
      : SizedBox(width: double.infinity, height: 0),
)
```

**Panel animation:** `AnimatedSize` smoothly animates the height change over 300ms with `easeInOut` curve. When closed, a zero-height `SizedBox` is rendered (with `width: double.infinity` to maintain the layout width). When open, the four `PhaseDurationControl` widgets appear.

**Each PhaseDurationControl's onChanged data flow:**

1. User taps the "+" button on "Breathe in" (currently showing "4s")
2. `onChanged(5)` is called
3. Dispatches `UpdatePhaseDuration(phaseType: PhaseType.breatheIn, seconds: 5)`
4. BLoC handler:
  - Clamps value: `5.clamp(2, 10)` = 5
  - Updates ONLY `breatheInDuration` to 5 via `config.copyWith(breatheInDuration: 5)`
  - Sets `selectedPresetDuration` to `null` — this is critical! It clears the preset chip selection because the user is now in "custom timing" mode
5. New state emitted → the "Breathe in" control shows "5s", ALL duration preset chips ("3s", "4s", "5s", "10s") appear unselected because `selectedPresetDuration` is `null` and none match

### 6.9 Sound Toggle

```dart
Row(children: [
  Expanded(child: Column(children: [title: 'Sound', subtitle: 'Gentle chime between phases'])),
  Switch(
    value: s.config.soundEnabled,
    onChanged: (_) => ctx.read<BreathingSetupBloc>().add(const ToggleSound()),
    activeTrackColor: isDark ? AppColors.buttonBgColorDark : AppColors.buttonBgColorLight,
    inactiveTrackColor: isDark ? Colors.white24 : Colors.grey.shade300,
  ),
])
```

**Data flow on toggle:**

1. User flips the switch
2. `onChanged` fires (the `_` parameter is ignored — it's the new bool value, but we just toggle)
3. Dispatches `ToggleSound()` to BLoC
4. BLoC handler: `config.copyWith(soundEnabled: !state.config.soundEnabled)`
5. New state emitted → switch visual updates

Note: The `onChanged` callback ignores the Switch's built-in value and always dispatches a toggle event. This means the BLoC is the single source of truth, not the Switch widget itself.

### 6.10 Start Button

```dart
Container(
  height: 56,
  decoration: BoxDecoration(
    color: isDark ? AppColors.buttonBgColorDark : AppColors.buttonBgColorLight,
    borderRadius: BorderRadius.circular(50),
  ),
  child: ElevatedButton(
    onPressed: () => Navigator.of(ctx).pushNamed('/breathing', arguments: s.config),
    style: ElevatedButton.styleFrom(
      backgroundColor: Colors.transparent,
      shadowColor: Colors.transparent,
      foregroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(50)),
      textStyle: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
    ),
    child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
      Text('Start breathing'),
      SizedBox(width: 8),
      SvgPicture.asset('assets/icons/fast_wind.svg', width: 18, height: 18,
        colorFilter: ColorFilter.mode(Colors.white, BlendMode.srcIn)),
    ]),
  ),
)
```

The button uses a technique of wrapping a transparent `ElevatedButton` inside a colored `Container` to get the custom background color while preserving the button's ink splash and tap behavior.

**Data flow on press:**

1. User taps "Start breathing"
2. `Navigator.of(ctx).pushNamed('/breathing', arguments: s.config)` is called
3. `s.config` is the current `BreathingConfig` from the BLoC state — capturing the user's chosen durations, rounds, and sound preference
4. The `onGenerateRoute` in `app.dart` matches `/breathing`, casts `settings.arguments as BreathingConfig`, creates `BreathingScreen(config: config)`
5. A `MaterialPageRoute` transition animates the breathing screen into view
6. The setup screen remains in the navigation stack (user can pop back to it)

---

##  7. Setup Screen State Management

### 7.1 Initial State

When `BreathingSetupBloc()` is created, the initial state is:

```dart
BreathingSetupState(
  config: BreathingConfig(
    breatheInDuration: 4,
    holdInDuration: 4,
    breatheOutDuration: 4,
    holdOutDuration: 4,
    rounds: 4,
    soundEnabled: true,
  ),
  selectedPresetDuration: 4,     // "4s" chip starts selected
  isAdvancedTimingOpen: false,   // Advanced panel starts collapsed
)
```

### 7.2 Event → State Transition Table


| Event                                     | Handler                   | State Changes                                                                                                                                                                          | Side Effects |
| ----------------------------------------- | ------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------ |
| `SelectDuration(seconds)`                 | `_onSelectDuration`       | `config.breatheInDuration` = seconds, `config.holdInDuration` = seconds, `config.breatheOutDuration` = seconds, `config.holdOutDuration` = seconds, `selectedPresetDuration` = seconds | None         |
| `SelectRounds(rounds)`                    | `_onSelectRounds`         | `config.rounds` = rounds                                                                                                                                                               | None         |
| `ToggleAdvancedTiming()`                  | `_onToggleAdvancedTiming` | `isAdvancedTimingOpen` = !current                                                                                                                                                      | None         |
| `UpdatePhaseDuration(phaseType, seconds)` | `_onUpdatePhaseDuration`  | `config.[phaseType]Duration` = seconds.clamp(2,10), `selectedPresetDuration` = null                                                                                                    | None         |
| `ToggleSound()`                           | `_onToggleSound`          | `config.soundEnabled` = !current                                                                                                                                                       | None         |


### 7.3 The Sentinel Pattern for Nullable copyWith

The `selectedPresetDuration` field is `int?` — it can be `null` (when user is in advanced timing mode). The standard `copyWith` pattern `selectedPresetDuration ?? this.selectedPresetDuration` cannot distinguish between "caller didn't pass this parameter" and "caller explicitly passed null". Both would keep the old value.

The solution:

```dart
const _sentinel = Object();

BreathingSetupState copyWith({
  BreathingConfig? config,
  Object? selectedPresetDuration = _sentinel,  // Default is the sentinel, NOT null
  bool? isAdvancedTimingOpen,
}) {
  return BreathingSetupState(
    config: config ?? this.config,
    selectedPresetDuration: identical(selectedPresetDuration, _sentinel)
        ? this.selectedPresetDuration          // Not provided → keep old value
        : selectedPresetDuration as int?,      // Provided (could be null) → use it
    isAdvancedTimingOpen: isAdvancedTimingOpen ?? this.isAdvancedTimingOpen,
  );
}
```

- If caller writes `copyWith()` → `selectedPresetDuration` defaults to `_sentinel` → `identical(_sentinel, _sentinel)` is true → keep old value
- If caller writes `copyWith(selectedPresetDuration: null)` → `identical(null, _sentinel)` is false → set to `null`
- If caller writes `copyWith(selectedPresetDuration: 5)` → `identical(5, _sentinel)` is false → set to `5`

This pattern is used in `_onUpdatePhaseDuration` to clear the preset: `emit(state.copyWith(config: updatedConfig, selectedPresetDuration: null))`.

---

## 8. Breathing Screen — Section-by-Section

### 8.1 Widget Tree

```
BreathingScreen (StatelessWidget, receives BreathingConfig)
└── BlocProvider<BreathingSessionBloc>(
      create: BreathingSessionBloc()..add(StartSession(config))
    )
    └── _Content (StatelessWidget)
        └── Scaffold
            └── Container (full-screen gradient)
                └── Stack
                    ├── _clouds() — 2 Positioned SVG clouds
                    ├── [if dark] Positioned.fill stars.svg
                    └── SafeArea
                        └── BlocConsumer<BreathingSessionBloc, BreathingSessionState>
                            ├── listener: if SessionCompleted → pushReplacementNamed('/finish')
                            └── builder:
                                ├── if GetReady → _getReady()
                                ├── if Breathing → _breathing()
                                └── otherwise → SizedBox.shrink()
```

The critical line is in the `BlocProvider.create`:

```dart
create: (_) => BreathingSessionBloc()..add(StartSession(config))
```

The `..add()` cascade immediately dispatches `StartSession` on the newly created bloc **before the first build even happens**. This means:

- The timer starts counting down immediately
- By the time the first frame renders, the state is already `GetReady(countdown: 3)`

### 8.2 Background Layer

Same pattern as Setup Screen but with only **2 clouds** instead of 5:


| Cloud     | Position                    | Size            |
| --------- | --------------------------- | --------------- |
| Top-right | `right: -20, top: h × 0.03` | `cw(0.28, 200)` |
| Mid-left  | `left: -30, top: h × 0.35`  | `cw(0.3, 200)`  |


This creates a cleaner, less cluttered background to keep focus on the breathing exercise.

### 8.3 Top Bar — Close Button + Theme Toggle

```dart
Widget _topBar(BuildContext ctx, bool isDark) {
  return Padding(
    padding: EdgeInsets.symmetric(horizontal: 20, vertical: 12),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        // LEFT: Close button (X)
        GestureDetector(
          onTap: () {
            ctx.read<BreathingSessionBloc>().add(const CancelSession());
            Navigator.of(ctx).pop();
          },
          child: Container(
            width: 24, height: 24,
            decoration: BoxDecoration(shape: BoxShape.circle, color: bg),
            child: Center(child: SvgPicture.asset('assets/icons/icon_cross.svg',
              width: 12, height: 12, colorFilter: ...)),
          ),
        ),
        // RIGHT: Theme toggle (same as other screens)
        GestureDetector(
          onTap: () => ctx.read<ThemeCubit>().toggleTheme(),
          child: SvgPicture.asset(isDark ? '.../icon_sun.svg' : '.../icon_moon.svg', ...),
        ),
      ],
    ),
  );
}
```

**Close button data flow:**

1. User taps the X icon
2. `ctx.read<BreathingSessionBloc>().add(const CancelSession())` — tells the BLoC to stop the timer
3. `Navigator.of(ctx).pop()` — pops the breathing screen off the navigation stack, returning to the setup screen
4. In the BLoC, `_onCancelSession` cancels the timer and emits `SessionInitial`
5. Since the screen is being popped, the BLoC will also be disposed (its `close()` method cancels timer and disposes audio player)

The close button is a 24×24 circle container with a 12×12 cross SVG inside. Background color: `#EFE6F0` in light mode, `#28002A` in dark mode.

### 8.4 BlocConsumer — Listener vs Builder

```dart
BlocConsumer<BreathingSessionBloc, BreathingSessionState>(
  listener: (ctx, s) {
    if (s is SessionCompleted) {
      Navigator.of(ctx).pushReplacementNamed('/finish', arguments: s.config);
    }
  },
  builder: (ctx, s) {
    if (s is GetReady) return _getReady(ctx, s, isDark);
    if (s is Breathing) return _breathing(ctx, s, isDark);
    return const SizedBox.shrink();
  },
)
```

Why `BlocConsumer` and not just `BlocBuilder`?

- `**builder**` returns widgets — it decides what to display for each state type
- `**listener**` performs side effects that should only happen once — navigation. If we put `pushReplacementNamed` inside `builder`, it would be called every time the widget rebuilds, potentially causing duplicate navigations. The `listener` is guaranteed to fire exactly once per state change.

When the session completes:

1. BLoC emits `SessionCompleted(config: ...)`
2. `listener` fires: `pushReplacementNamed('/finish', arguments: s.config)`
3. `pushReplacementNamed` replaces the breathing screen with the finish screen — the user cannot navigate back to mid-session
4. The config is passed along so the finish screen's "Start again" button can relaunch with the same settings

### 8.5 Get Ready Sub-Screen

Rendered when state is `GetReady`:

```
Column
├── _topBar (X button + theme toggle)
├── Spacer()
├── Container 150×150 (circle, white/dark bg, thin border)
│   └── Text: countdown number (fontSize: 56, w300)
├── SizedBox(height: 24)
├── Text: "Get ready" (fontSize: 24, w700)
├── SizedBox(height: 6)
├── Text: "Get going on your breathing session." (fontSize: 14, w400)
└── Spacer(flex: 2)
```

The `Spacer()` at the top and `Spacer(flex: 2)` at the bottom create a layout where the content is positioned roughly in the upper-center third of the screen. The 2:1 flex ratio means the bottom spacer is twice as tall as the top one, pushing the circle upward.

The countdown circle has:

- Fixed size: 150×150 (NOT animated, unlike the breathing bubble)
- Background: white in light mode, `#383840` (`bubbleBgDark`) in dark mode
- Border: `Colors.white10` in dark mode, `Colors.grey.shade200` in light mode
- The countdown number (3, 2, 1) updates every second

### 8.6 Breathing Sub-Screen

Rendered when state is `Breathing`. This is the main exercise screen:

```
Column
├── _topBar
└── Expanded
    └── Center
        └── ConstrainedBox(maxWidth: 400)
            └── SingleChildScrollView
                └── Padding(horizontal: 20)
                    └── Column(mainAxisSize: min)
                        ├── SizedBox(height: 20)
                        ├── Text: "You're a natural" (12, secondary)
                        ├── SizedBox(height: 20)
                        ├── BreathingBubble(phase, secondsRemaining, phaseDuration, isDark)
                        ├── SizedBox(height: 20)
                        ├── Text: phase.label (24, w700, primary)
                        ├── SizedBox(height: 4)
                        ├── Text: phase.subtitle (14, w400, secondary)
                        ├── SizedBox(height: 24)
                        ├── Progress bar (ClipRRect > SizedBox 8×240 > Stack)
                        ├── SizedBox(height: 8)
                        ├── Text: "Cycle X of Y" (12)
                        ├── SizedBox(height: 16)
                        ├── Pause/Resume button
                        └── SizedBox(height: 20)
```

**The `_dur()` helper** resolves the current phase's configured duration:

```dart
int _dur(Breathing s) {
  switch (s.currentPhase) {
    case BreathingPhase.breatheIn:  return s.config.breatheInDuration;
    case BreathingPhase.holdIn:     return s.config.holdInDuration;
    case BreathingPhase.breatheOut: return s.config.breatheOutDuration;
    case BreathingPhase.holdOut:    return s.config.holdOutDuration;
  }
}
```

This is passed to `BreathingBubble` as `phaseDuration` so the bubble knows the total duration of the current phase for its scale calculation.

**Progress Bar:**

```dart
ClipRRect(
  borderRadius: BorderRadius.circular(4),
  child: SizedBox(height: 8, width: 240,
    child: Stack(children: [
      // Background track — full width, solid color
      Positioned.fill(child: ColoredBox(
        color: isDark ? Color(0xFF28002A) : Color(0xFF6C0862),
      )),
      // Fill — fraction of width, gradient
      FractionallySizedBox(
        widthFactor: s.progress.clamp(0.0, 1.0),
        child: Container(decoration: BoxDecoration(
          gradient: LinearGradient(colors: [AppColors.gradientStart, AppColors.gradientEnd]),
        )),
      ),
    ]),
  ),
)
```

- Fixed dimensions: 240px wide, 8px tall, 4px border radius
- Background track: deep purple (`#6C0862` light, `#28002A` dark)
- Fill: orange-to-purple gradient (`#FF8A00` → `#6C0862`), width = `s.progress × 240px`
- `s.progress` comes from the `Breathing` state's computed property (see Section 10)
- `clamp(0.0, 1.0)` ensures the fill never exceeds the track

**Pause/Resume Button:**

```dart
GestureDetector(
  onTap: () {
    if (s.isPaused) {
      ctx.read<BreathingSessionBloc>().add(const ResumeSession());
    } else {
      ctx.read<BreathingSessionBloc>().add(const PauseSession());
    }
  },
  child: Container(
    padding: EdgeInsets.symmetric(horizontal: 28, vertical: 12),
    decoration: BoxDecoration(
      color: isDark ? AppColors.buttonBgColorDark : AppColors.crossIconBg,
      borderRadius: BorderRadius.circular(50),
    ),
    child: Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(s.isPaused ? Icons.play_arrow : Icons.pause, size: 16),
      SizedBox(width: 6),
      Text(s.isPaused ? 'Resume' : 'Pause', fontSize: 14, w600),
    ]),
  ),
)
```

**Data flow on pause:**

1. User taps the "Pause" button while `s.isPaused == false`
2. Dispatches `PauseSession()` to BLoC
3. BLoC handler `_onPauseSession`: cancels the `Timer.periodic`, emits `currentState.copyWith(isPaused: true)`
4. Timer stops → no more `TimerTick` events → countdown freezes
5. UI updates: icon changes to play arrow, text changes to "Resume", bubble freezes at current size

**Data flow on resume:**

1. User taps the "Resume" button while `s.isPaused == true`
2. Dispatches `ResumeSession()` to BLoC
3. BLoC handler `_onResumeSession`: emits `currentState.copyWith(isPaused: false)`, starts a new `Timer.periodic(1s)`
4. Timer resumes → `TimerTick` events flow again → countdown continues from where it paused
5. UI updates: icon changes to pause, text changes to "Pause", bubble resumes animation

---

## 9. The Breathing Bubble — Animation Deep Dive

### 9.1 Overview

`BreathingBubble` is a `StatelessWidget`. It does NOT use `AnimationController`, `Ticker`, or explicit animation classes. Instead, it uses Flutter's **implicit animation** via `AnimatedContainer`. Every time the BLoC emits a new state (once per second), the bubble rebuilds with a new `targetScale`, and `AnimatedContainer` smoothly interpolates between the old and new sizes.

### 9.2 Scale Calculation — The Exact Formulas

The bubble computes `targetScale` as a value between 0.5 (contracted) and 1.0 (expanded):

```dart
double targetScale;
switch (phase) {
  case BreathingPhase.breatheIn:
    final p = 1.0 - (secondsRemaining / phaseDuration);
    targetScale = 0.5 + (0.5 * p);
    break;
  case BreathingPhase.holdIn:
    targetScale = 1.0;
    break;
  case BreathingPhase.breatheOut:
    final p = 1.0 - (secondsRemaining / phaseDuration);
    targetScale = 1.0 - (0.5 * p);
    break;
  case BreathingPhase.holdOut:
    targetScale = 0.5;
    break;
}
```

**Breathe In (expanding):**

- `p` = progress through the phase (0.0 at start → 1.0 at end)
- `p = 1.0 - (secondsRemaining / phaseDuration)`
- Example with 4-second breathe-in:
  - secondsRemaining=4: p = 1 - 4/4 = 0.0, scale = 0.5 + 0 = **0.50**
  - secondsRemaining=3: p = 1 - 3/4 = 0.25, scale = 0.5 + 0.125 = **0.625**
  - secondsRemaining=2: p = 1 - 2/4 = 0.5, scale = 0.5 + 0.25 = **0.75**
  - secondsRemaining=1: p = 1 - 1/4 = 0.75, scale = 0.5 + 0.375 = **0.875**
  - (When secondsRemaining reaches 0, phase transitions to holdIn → scale jumps to 1.0)

**Hold In (fully expanded):**

- `targetScale = 1.0` — constant. No animation happens during hold phases because the target never changes. The bubble stays at maximum size.

**Breathe Out (contracting):**

- Same progress formula: `p = 1.0 - (secondsRemaining / phaseDuration)`
- `targetScale = 1.0 - (0.5 * p)` — shrinks from 1.0 to 0.5
- Example with 4-second breathe-out:
  - secondsRemaining=4: p = 0.0, scale = 1.0 - 0 = **1.0**
  - secondsRemaining=3: p = 0.25, scale = 1.0 - 0.125 = **0.875**
  - secondsRemaining=2: p = 0.5, scale = 1.0 - 0.25 = **0.75**
  - secondsRemaining=1: p = 0.75, scale = 1.0 - 0.375 = **0.625**
  - (Phase transitions to holdOut → scale jumps to 0.5)

**Hold Out (fully contracted):**

- `targetScale = 0.5` — constant. Bubble stays at minimum size.

### 9.3 Size Computation

```dart
final baseSize = MediaQuery.of(context).size.width * 0.5;
final size = baseSize.clamp(140.0, 220.0);
// Rendered dimensions:
width: size * targetScale
height: size * targetScale
```

On a 390px wide phone: `390 * 0.5 = 195px` (within 140-220 range, so no clamping).

- At scale 1.0: bubble is 195×195px
- At scale 0.5: bubble is 97.5×97.5px

On a 320px wide phone: `320 * 0.5 = 160px`.

- At scale 1.0: 160×160px
- At scale 0.5: 80×80px (but wait — 80 < 140*0.5=70, so this is fine since the clamp applies to `size`, not `size*targetScale`)

On a 500px wide tablet: `500 * 0.5 = 250px` → clamped to 220px.

- At scale 1.0: 220×220px
- At scale 0.5: 110×110px

### 9.4 The AnimatedContainer — How the Smoothness Works

```dart
AnimatedContainer(
  duration: const Duration(milliseconds: 900),
  curve: Curves.easeInOut,
  width: size * targetScale,
  height: size * targetScale,
  decoration: BoxDecoration(...),
  child: Center(child: Text('$secondsRemaining', ...)),
)
```

`AnimatedContainer` internally creates an `AnimationController` that interpolates between old and new values of any changed property (width, height, decoration, etc.) over the specified duration using the specified curve.

**The 900ms vs 1000ms relationship is key to the smooth feel:**

- The BLoC timer ticks every **1000ms**, sending a new `TimerTick` event
- Each tick causes a new state emission with updated `secondsRemaining`
- The `BreathingBubble` rebuilds with a new `targetScale`
- `AnimatedContainer` begins a **900ms** animation toward the new target
- The animation completes **100ms before** the next tick arrives
- This 100ms gap means the bubble briefly rests at its target before the next movement begins
- The `Curves.easeInOut` curve means the animation starts slow, speeds up in the middle, and slows down at the end — creating a breathing-like organic feel

If the animation duration were 1000ms (same as tick interval), each new animation would immediately interrupt the previous one, causing a slightly jerky feel. The 900ms duration ensures each animation segment completes cleanly.

### 9.5 Visual Appearance

```dart
decoration: BoxDecoration(
  shape: BoxShape.circle,
  color: isDark ? AppColors.bubbleBgDark : Colors.white,
  border: Border.all(
    color: isDark ? Colors.white10 : Colors.grey.shade200,
  ),
  boxShadow: isDark ? [] : [
    BoxShadow(
      color: AppColors.gradientEnd.withValues(alpha: 0.1),  // #6C0862 at 10%
      blurRadius: 20, spreadRadius: 5,
    ),
  ],
),
```

- **Shape:** Always a perfect circle
- **Color:** White in light mode, dark gray `#383840` in dark mode
- **Border:** 10% white in dark mode (very subtle), light gray in light mode
- **Shadow:** Only in light mode — a purple-tinted glow (10% opacity of `#6C0862`) with 20px blur and 5px spread. In dark mode, no shadow (the dark background makes it unnecessary)

### 9.6 Countdown Text Inside the Bubble

```dart
Text(
  '$secondsRemaining',
  style: TextStyle(
    color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimary,
    fontSize: 44 * targetScale,
    fontWeight: FontWeight.w300,
  ),
)
```

The text size scales proportionally with the bubble: `fontSize = 44 * targetScale`.

- At scale 1.0: 44px
- At scale 0.5: 22px
- At scale 0.75: 33px

This prevents the number from looking oversized in a small bubble or undersized in a large one.

---

## 10. Session State Management — Timer & Phase Machine

### 10.1 The Complete State Machine

```mermaid
stateDiagram-v2
    [*] --> SessionInitial
    SessionInitial --> GetReady : StartSession(config)
    GetReady --> GetReady : TimerTick [countdown > 1]
    GetReady --> Breathing : TimerTick [countdown == 1]
    Breathing --> Breathing : TimerTick [secondsRemaining > 1]
    Breathing --> Breathing : TimerTick [phase complete, more phases/cycles]
    Breathing --> SessionCompleted : TimerTick [last phase of last cycle]
    Breathing --> Breathing : PauseSession [isPaused = true, timer stopped]
    Breathing --> Breathing : ResumeSession [isPaused = false, timer restarted]
    Breathing --> SessionInitial : CancelSession
    SessionCompleted --> [*]
```



### 10.2 Internal Mechanics

The BLoC holds two mutable resources:

```dart
Timer? _timer;
final AudioPlayer _audioPlayer = AudioPlayer();
```

`**_startTimer()`:**

```dart
void _startTimer() {
  _cancelTimer();  // Always cancel existing timer first (prevents double-timers)
  _timer = Timer.periodic(
    const Duration(seconds: 1),
    (_) => add(const TimerTick()),
  );
}
```

The timer's callback does one thing: dispatch a `TimerTick` event to itself. This keeps all logic inside event handlers (pure functions on the BLoC) rather than in the timer callback, which is important for testability and predictability.

`**_cancelTimer()`:**

```dart
void _cancelTimer() {
  _timer?.cancel();
  _timer = null;
}
```

### 10.3 StartSession Flow — Step by Step

```dart
void _onStartSession(StartSession event, Emitter<BreathingSessionState> emit) {
  emit(GetReady(countdown: 3, config: event.config));
  _startTimer();
}
```

1. Immediately emit `GetReady(countdown: 3, config: ...)` — UI shows "3" in the circle
2. Start the periodic timer (1 tick per second)

### 10.4 GetReady Countdown — Step by Step

```dart
void _handleGetReadyTick(GetReady currentState, Emitter<BreathingSessionState> emit) {
  if (currentState.countdown > 1) {
    emit(GetReady(countdown: currentState.countdown - 1, config: currentState.config));
  } else {
    _playChime(currentState.config.soundEnabled);
    emit(Breathing(
      config: currentState.config,
      currentPhase: BreathingPhase.breatheIn,
      secondsRemaining: currentState.config.breatheInDuration,
      currentCycle: 1,
    ));
  }
}
```

Timeline (assuming sound enabled):


| Second | Tick         | State After                                         | UI Shows                     |
| ------ | ------------ | --------------------------------------------------- | ---------------------------- |
| 0      | StartSession | GetReady(countdown: 3)                              | "3" + "Get ready"            |
| 1      | TimerTick    | GetReady(countdown: 2)                              | "2" + "Get ready"            |
| 2      | TimerTick    | GetReady(countdown: 1)                              | "1" + "Get ready"            |
| 3      | TimerTick    | Breathing(breatheIn, secondsRemaining: 4, cycle: 1) | Bubble appears, "Breathe in" |


At second 3, the chime plays and the first breathing phase begins.

### 10.5 Breathing Tick — Phase Progression

```dart
void _handleBreathingTick(Breathing currentState, Emitter<BreathingSessionState> emit) {
  if (currentState.secondsRemaining > 1) {
    emit(currentState.copyWith(secondsRemaining: currentState.secondsRemaining - 1));
  } else {
    _moveToNextPhase(currentState, emit);
  }
}
```

When `secondsRemaining` reaches 1, the NEXT tick triggers `_moveToNextPhase`.

### 10.6 Phase Transition — _moveToNextPhase

```dart
void _moveToNextPhase(Breathing currentState, Emitter<BreathingSessionState> emit) {
  final nextPhase = currentState.currentPhase.next;
  final isNewCycle = nextPhase == BreathingPhase.breatheIn;
  final nextCycle = isNewCycle ? currentState.currentCycle + 1 : currentState.currentCycle;

  // Session complete?
  if (isNewCycle && nextCycle > currentState.config.rounds) {
    _cancelTimer();
    _playChime(currentState.config.soundEnabled);
    emit(SessionCompleted(config: currentState.config));
    return;
  }

  // New cycle chime
  if (isNewCycle) {
    _playChime(currentState.config.soundEnabled);
  }

  // Duration lookup for next phase
  int nextDuration;
  switch (nextPhase) {
    case BreathingPhase.breatheIn:  nextDuration = currentState.config.breatheInDuration;
    case BreathingPhase.holdIn:     nextDuration = currentState.config.holdInDuration;
    case BreathingPhase.breatheOut: nextDuration = currentState.config.breatheOutDuration;
    case BreathingPhase.holdOut:    nextDuration = currentState.config.holdOutDuration;
  }

  emit(Breathing(
    config: currentState.config,
    currentPhase: nextPhase,
    secondsRemaining: nextDuration,
    currentCycle: nextCycle,
  ));
}
```

**Complete timeline for a 2-round, 2-second-per-phase session:**


| Sec | Event                        | Phase      | Remaining | Cycle | Audio                    |
| --- | ---------------------------- | ---------- | --------- | ----- | ------------------------ |
| 0   | StartSession                 | —          | —         | —     | —                        |
| 0   | → emit                       | GetReady   | 3         | —     | —                        |
| 1   | TimerTick                    | GetReady   | 2         | —     | —                        |
| 2   | TimerTick                    | GetReady   | 1         | —     | —                        |
| 3   | TimerTick                    | breatheIn  | 2         | 1     | chime                    |
| 4   | TimerTick                    | breatheIn  | 1         | 1     | —                        |
| 5   | TimerTick → _moveToNextPhase | holdIn     | 2         | 1     | —                        |
| 6   | TimerTick                    | holdIn     | 1         | 1     | —                        |
| 7   | TimerTick → _moveToNextPhase | breatheOut | 2         | 1     | —                        |
| 8   | TimerTick                    | breatheOut | 1         | 1     | —                        |
| 9   | TimerTick → _moveToNextPhase | holdOut    | 2         | 1     | —                        |
| 10  | TimerTick                    | holdOut    | 1         | 1     | —                        |
| 11  | TimerTick → _moveToNextPhase | breatheIn  | 2         | 2     | chime (new cycle)        |
| 12  | TimerTick                    | breatheIn  | 1         | 2     | —                        |
| 13  | TimerTick → _moveToNextPhase | holdIn     | 2         | 2     | —                        |
| 14  | TimerTick                    | holdIn     | 1         | 2     | —                        |
| 15  | TimerTick → _moveToNextPhase | breatheOut | 2         | 2     | —                        |
| 16  | TimerTick                    | breatheOut | 1         | 2     | —                        |
| 17  | TimerTick → _moveToNextPhase | holdOut    | 2         | 2     | —                        |
| 18  | TimerTick                    | holdOut    | 1         | 2     | —                        |
| 19  | TimerTick → _moveToNextPhase | —          | —         | 3 > 2 | chime (session complete) |
| 19  | → emit SessionCompleted      | —          | —         | —     | timer cancelled          |


### 10.7 Audio Playback

```dart
void _playChime(bool soundEnabled) {
  if (!soundEnabled) return;
  _audioPlayer.stop();                           // Stop any currently playing chime
  _audioPlayer.play(AssetSource('chime.mp3'));   // Play from Flutter assets
}
```

Chime plays at three moments:

1. **Session start** — when GetReady transitions to Breathing (first breatheIn)
2. **Cycle boundary** — when holdOut transitions to breatheIn of a new cycle
3. **Session end** — when the last phase completes

The `_audioPlayer.stop()` before `play()` ensures that if a chime is still playing from a previous trigger, it doesn't overlap.

### 10.8 Progress Calculation

The `Breathing` state computes progress as a fraction of the total session:

```dart
int get totalElapsed {
  int elapsed = 0;
  // Full completed cycles
  elapsed += (currentCycle - 1) * config.cycleDuration;
  // Phases completed in current cycle
  BreathingPhase phase = BreathingPhase.breatheIn;
  while (phase != currentPhase) {
    elapsed += _phaseDuration(phase);
    phase = phase.next;
  }
  // Time elapsed in current phase
  elapsed += _phaseDuration(currentPhase) - secondsRemaining;
  return elapsed;
}

double get progress {
  if (totalDuration == 0) return 0;
  return totalElapsed / totalDuration;
}
```

Example: Cycle 2, phase breatheOut, secondsRemaining 3 (out of 4s per phase, 4 rounds):

- Completed cycles: `(2-1) * 16 = 16 seconds`
- Phases in current cycle before breatheOut: breatheIn (4s) + holdIn (4s) = 8 seconds
- Time in current phase: `4 - 3 = 1 second`
- Total elapsed: `16 + 8 + 1 = 25 seconds`
- Total duration: `16 * 4 = 64 seconds`
- Progress: `25 / 64 = 0.390625` → progress bar is ~39% filled

### 10.9 Cleanup

```dart
@override
Future<void> close() {
  _cancelTimer();
  _audioPlayer.dispose();
  return super.close();
}
```

When the BLoC is closed (screen is disposed), both the timer and audio player are cleaned up to prevent memory leaks and orphaned timers.

---

## 11. Finish Screen — Section-by-Section

### 11.1 Widget Tree

```
FinishScreen (StatefulWidget, receives BreathingConfig)
└── _FinishScreenState
    └── Scaffold
        └── Container (full-screen gradient)
            └── Stack
                ├── _clouds() — 2 clouds
                ├── [if dark] Positioned.fill stars.svg
                └── SafeArea
                    └── Center
                        └── ConstrainedBox(maxWidth: 400)
                            └── Padding(horizontal: 24)
                                └── Column
                                    ├── SizedBox(height: 12)
                                    ├── Align(topRight) — theme toggle
                                    ├── Spacer()
                                    ├── Lottie checkmark (120×120)
                                    ├── SizedBox(height: 24)
                                    ├── Title: "You did it! 🎉"
                                    ├── SizedBox(height: 12)
                                    ├── Message text
                                    ├── SizedBox(height: 32)
                                    ├── Start Again button (gradient)
                                    ├── SizedBox(height: 16)
                                    ├── Back to Set Up button
                                    └── Spacer()
```

### 11.2 Why StatefulWidget?

Unlike the other screens which are `StatelessWidget`, `FinishScreen` is a `StatefulWidget` because it needs `initState` to kick off the async `.lottie` file loading:

```dart
class _FinishScreenState extends State<FinishScreen> {
  late final Future<Uint8List> _animationBytes;

  @override
  void initState() {
    super.initState();
    _animationBytes = loadDotLottieAsset('assets/animations/green_check.lottie');
  }
}
```

The `Future` is stored in a field so it's created only once (in `initState`), not on every build. This prevents re-loading the animation on every rebuild (which would happen with theme changes).

### 11.3 Lottie Checkmark Animation

```dart
SizedBox(
  width: 120, height: 120,
  child: FutureBuilder<Uint8List>(
    future: _animationBytes,
    builder: (context, snapshot) {
      if (snapshot.hasData) {
        return Lottie.memory(snapshot.data!, repeat: false);
      }
      return const SizedBox.shrink();
    },
  ),
)
```

- **Loading state:** `SizedBox.shrink()` — invisible (no loading spinner)
- **Loaded state:** `Lottie.memory(bytes, repeat: false)` — plays the green checkmark animation exactly once, then holds on the final frame
- **Size:** Fixed 120×120 container

The animation loading involves:

1. `loadDotLottieAsset` loads `green_check.lottie` from Flutter assets via `rootBundle.load()`
2. The `.lottie` file is a ZIP archive
3. `ZipDecoder` extracts it
4. The first `.json` file inside the `animations/` folder is extracted
5. The JSON bytes are returned as `Uint8List`
6. `Lottie.memory()` parses the JSON and renders the animation

### 11.4 Background Clouds

Only 2 clouds on the finish screen:


| Cloud       | Position                     | Size            |
| ----------- | ---------------------------- | --------------- |
| Top-right   | `right: -20, top: h × 0.03`  | `cw(0.28, 200)` |
| Bottom-left | `left: -30, bottom: h × 0.1` | `cw(0.3, 200)`  |


Note: The bottom cloud uses `bottom: h × 0.1` instead of `top: h × 0.35` like the breathing screen. This places it lower to frame the congratulatory content.

### 11.5 Start Again Button

```dart
Container(
  width: double.infinity, height: 52,
  decoration: BoxDecoration(
    gradient: LinearGradient(colors: [AppColors.gradientStart, AppColors.gradientEnd]),
    borderRadius: BorderRadius.circular(50),
  ),
  child: ElevatedButton(
    onPressed: () => Navigator.of(context).pushReplacementNamed('/breathing', arguments: config),
    style: ElevatedButton.styleFrom(
      backgroundColor: Colors.transparent,
      shadowColor: Colors.transparent,
      foregroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(50)),
    ),
    child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
      Text('Start again'),
      SizedBox(width: 6),
      Text('🚀', style: TextStyle(fontSize: 16)),
    ]),
  ),
)
```

This button uses the orange-to-purple gradient (`#FF8A00` → `#6C0862`), distinguishing it visually from the setup screen's solid-color button.

**Data flow on tap:**

1. User taps "Start again"
2. `Navigator.of(context).pushReplacementNamed('/breathing', arguments: config)`
3. `pushReplacementNamed` replaces the finish screen with a new breathing screen — the finish screen is removed from the stack
4. The `config` is the SAME `BreathingConfig` passed to the finish screen, meaning the user repeats the exact same session
5. The new `BreathingScreen` creates a fresh `BreathingSessionBloc`, dispatches `StartSession(config)`, and the 3-2-1 countdown begins again

### 11.6 Back to Set Up Button

```dart
Container(
  width: double.infinity, height: 48,
  decoration: BoxDecoration(
    color: isDark
        ? AppColors.cardDark                               // 8% white
        : AppColors.backToSetup.withValues(alpha: 0.08),   // 8% of #6C0862
    borderRadius: BorderRadius.circular(50),
  ),
  child: TextButton(
    onPressed: () => Navigator.of(context).pushNamedAndRemoveUntil('/', (route) => false),
    child: Text('Back to set up', style: TextStyle(
      color: isDark ? AppColors.textPrimaryDark : AppColors.backToSetup,
      fontSize: 14, fontWeight: FontWeight.w600,
    )),
  ),
)
```

**Data flow on tap:**

1. User taps "Back to set up"
2. `Navigator.of(context).pushNamedAndRemoveUntil('/', (route) => false)`
3. The predicate `(route) => false` means "remove ALL existing routes from the stack"
4. Then push the `/` route (Setup Screen) as the only route in the stack
5. This completely resets the navigation — there are no back-navigable screens
6. A fresh `SetupScreen` is created, which creates a fresh `BreathingSetupBloc` with default state (4s per phase, 4 rounds, sound on)

---

## 12. Reusable Widgets Deep Dive

### 12.1 DurationChip

```dart
class DurationChip extends StatelessWidget {
  final String label;
  final bool isSelected;
  final bool isDark;
  final VoidCallback onTap;
}
```

Used for both the "Breath duration" chips (3s, 4s, 5s, 10s) and the "Rounds" chips (2 quick, 4 calm, 6 deep, 8 zen) on the setup screen.

**Visual states (4 combinations):**


| Selected? | Dark? | Background | Border          | Text Color | Font Weight |
| --------- | ----- | ---------- | --------------- | ---------- | ----------- |
| No        | No    | `#F7F7F7`  | `#F5F5F5` (1px) | `#737373`  | w400        |
| No        | Yes   | `#141414`  | `#292929` (1px) | `#D4D4D4`  | w400        |
| Yes       | No    | `#FFF8F0`  | `#E47B00` (1px) | `#E47B00`  | w600        |
| Yes       | Yes   | `#3D2E1A`  | `#E47B00` (1px) | `#E47B00`  | w600        |


The chip is wrapped in `AnimatedContainer(duration: 200ms)` so color transitions are smooth when selection changes. The pill shape comes from `borderRadius: BorderRadius.circular(50)`.

Text uses `maxLines: 1, overflow: TextOverflow.ellipsis` to handle long labels ("8 zen" is fine, but this guards against edge cases).

### 12.2 PhaseDurationControl

```dart
class PhaseDurationControl extends StatelessWidget {
  final String label;       // "Breathe in", "Hold in", etc.
  final int value;          // Current seconds value
  final bool isDark;
  final ValueChanged<int> onChanged;
}
```

Layout:

```
Container (rounded row, 12px padding, 8px bottom margin)
├── Expanded(Text: label)
├── _circleBtn(icon: minus, onTap: value > 2 ? decrement : null)
├── Padding(Text: "${value}s")
└── _circleBtn(icon: plus, onTap: value < 10 ? increment : null)
```

**Boundary behavior:**

- Minimum value: 2 seconds — the minus button becomes disabled (`onTap: null`)
- Maximum value: 10 seconds — the plus button becomes disabled
- Disabled icon color: `Colors.white38` (dark) or `Colors.grey.shade400` (light)
- Enabled icon color: `#FFFFFF` (dark) or `#141414` (light)

**Circle button construction:**

```dart
Widget _circleBtn({required IconData icon, VoidCallback? onTap}) {
  final enabled = onTap != null;
  return GestureDetector(
    onTap: onTap,
    child: Container(
      width: 26, height: 26,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: isDark ? AppColors.controlButtonDark : AppColors.controlButtonLight,
      ),
      child: Icon(icon, size: 14,
        color: isDark
            ? (enabled ? AppColors.controlIconDark : Colors.white38)
            : (enabled ? AppColors.controlIconLight : Colors.grey.shade400),
      ),
    ),
  );
}
```

The button is a 26×26 circle with a 14px icon inside. The `GestureDetector` with `onTap: null` still renders the button but doesn't respond to taps, acting as a visual-only disabled state (no splash, no callback).

### 12.3 AppPrimaryButton (WIP)

```dart
class AppPrimaryButton extends StatelessWidget {
  final VoidCallback onPressed;
  final String buttonTitle;
  final String? buttonSuffixIcon;
  final Color? buttonBackgroundColor;
  final EdgeInsets? buttonMainMargin;
  final EdgeInsets? buttonContentPadding;
}
```

This widget exists in the codebase but is **not used by any screen**. It wraps an `ElevatedButton` in an `Expanded` widget and shows a title with an optional SVG suffix icon (defaulting to `fast_wind.svg`).

It appears to be a work-in-progress reusable component that could replace the inline button implementations in the screens. The `Expanded` wrapper means it must be placed inside a `Row`, `Column`, or `Flex` widget — using it outside one would cause a layout error.

---

## 13. Complete Navigation & Data Flow Map

### 13.1 Screen Navigation Flow

```mermaid
flowchart TD
    subgraph setup ["Setup Screen (/)"]
        SetupContent["Config Card\n- Duration chips\n- Round chips\n- Advanced timing\n- Sound toggle"]
        StartBtn["Start breathing button"]
    end

    subgraph breathing ["/breathing"]
        GetReadyView["Get Ready\n3...2...1"]
        BreathingView["Breathing Exercise\n- Bubble animation\n- Phase labels\n- Progress bar\n- Pause/Resume"]
        CloseBtn["X close button"]
    end

    subgraph finish ["/finish"]
        FinishContent["Completion\n- Lottie checkmark\n- You did it!\n- Start again\n- Back to set up"]
    end

    StartBtn -->|"pushNamed('/breathing',\nargs: BreathingConfig)"| GetReadyView
    GetReadyView -->|"3s countdown\n(automatic)"| BreathingView
    BreathingView -->|"SessionCompleted\npushReplacementNamed('/finish',\nargs: config)"| FinishContent
    CloseBtn -->|"CancelSession() +\npop()"| SetupContent
    FinishContent -->|"Start again:\npushReplacementNamed('/breathing',\nargs: config)"| GetReadyView
    FinishContent -->|"Back to set up:\npushNamedAndRemoveUntil('/',\n_ => false)"| SetupContent
```



### 13.2 Complete Button Interaction Map

Every tappable element in the app and its exact effect:


| Screen    | Element                | Tap Action                                         | BLoC Event             | Navigation                           | Data Passed            |
| --------- | ---------------------- | -------------------------------------------------- | ---------------------- | ------------------------------------ | ---------------------- |
| Setup     | Moon/Sun icon          | `ThemeCubit.toggleTheme()`                         | —                      | —                                    | —                      |
| Setup     | "3s" chip              | `BreathingSetupBloc.add(SelectDuration(3))`        | `SelectDuration(3)`    | —                                    | —                      |
| Setup     | "4s" chip              | `BreathingSetupBloc.add(SelectDuration(4))`        | `SelectDuration(4)`    | —                                    | —                      |
| Setup     | "5s" chip              | `BreathingSetupBloc.add(SelectDuration(5))`        | `SelectDuration(5)`    | —                                    | —                      |
| Setup     | "10s" chip             | `BreathingSetupBloc.add(SelectDuration(10))`       | `SelectDuration(10)`   | —                                    | —                      |
| Setup     | "2 quick" chip         | `BreathingSetupBloc.add(SelectRounds(2))`          | `SelectRounds(2)`      | —                                    | —                      |
| Setup     | "4 calm" chip          | `BreathingSetupBloc.add(SelectRounds(4))`          | `SelectRounds(4)`      | —                                    | —                      |
| Setup     | "6 deep" chip          | `BreathingSetupBloc.add(SelectRounds(6))`          | `SelectRounds(6)`      | —                                    | —                      |
| Setup     | "8 zen" chip           | `BreathingSetupBloc.add(SelectRounds(8))`          | `SelectRounds(8)`      | —                                    | —                      |
| Setup     | Advanced timing header | `BreathingSetupBloc.add(ToggleAdvancedTiming())`   | `ToggleAdvancedTiming` | —                                    | —                      |
| Setup     | Phase +/- buttons      | `BreathingSetupBloc.add(UpdatePhaseDuration(...))` | `UpdatePhaseDuration`  | —                                    | —                      |
| Setup     | Sound switch           | `BreathingSetupBloc.add(ToggleSound())`            | `ToggleSound`          | —                                    | —                      |
| Setup     | "Start breathing"      | —                                                  | —                      | `pushNamed('/breathing')`            | `BreathingConfig`      |
| Breathing | X close button         | `BreathingSessionBloc.add(CancelSession())`        | `CancelSession`        | `pop()`                              | —                      |
| Breathing | Moon/Sun icon          | `ThemeCubit.toggleTheme()`                         | —                      | —                                    | —                      |
| Breathing | Pause button           | `BreathingSessionBloc.add(PauseSession())`         | `PauseSession`         | —                                    | —                      |
| Breathing | Resume button          | `BreathingSessionBloc.add(ResumeSession())`        | `ResumeSession`        | —                                    | —                      |
| Breathing | (auto) Session end     | —                                                  | —                      | `pushReplacementNamed('/finish')`    | `BreathingConfig`      |
| Finish    | Moon/Sun icon          | `ThemeCubit.toggleTheme()`                         | —                      | —                                    | —                      |
| Finish    | "Start again"          | —                                                  | —                      | `pushReplacementNamed('/breathing')` | Same `BreathingConfig` |
| Finish    | "Back to set up"       | —                                                  | —                      | `pushNamedAndRemoveUntil('/')`       | None (fresh setup)     |


### 13.3 Data Flow Through the Entire User Journey

```mermaid
flowchart LR
    subgraph configPhase ["Configuration Phase"]
        User["User selections"] --> SetupBloc["BreathingSetupBloc"]
        SetupBloc --> SetupState["BreathingSetupState\n.config: BreathingConfig"]
    end

    subgraph sessionPhase ["Session Phase"]
        SetupState -->|"pushNamed args"| SessionBloc["BreathingSessionBloc"]
        SessionBloc -->|"Timer.periodic 1s"| TimerTick["TimerTick events"]
        TimerTick --> SessionBloc
        SessionBloc --> SessionState["GetReady / Breathing /\nSessionCompleted"]
        SessionState -->|"phase, secondsRemaining,\nphaseDuration"| Bubble["BreathingBubble\ntargetScale calculation"]
        SessionState -->|"progress"| ProgressBar["Progress Bar\nwidthFactor"]
    end

    subgraph completionPhase ["Completion Phase"]
        SessionState -->|"pushReplacementNamed args"| FinishConfig["FinishScreen\n.config: BreathingConfig"]
        FinishConfig -->|"Start again"| SessionBloc
        FinishConfig -->|"Back to set up"| NewSetup["Fresh SetupScreen\n(default config)"]
    end
```



The `BreathingConfig` object is the central data carrier. It is:

1. **Created** in `BreathingSetupBloc` based on user selections
2. **Passed** via Navigator arguments to `BreathingScreen`
3. **Consumed** by `BreathingSessionBloc` to determine phase durations, round count, and sound preference
4. **Carried** through to `FinishScreen` via `SessionCompleted` state
5. **Reused** if the user taps "Start again" (same config, new session)
6. **Discarded** if the user taps "Back to set up" (fresh BLoC with defaults)

---

*End of walkthrough.*