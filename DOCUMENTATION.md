# Rekeens Flutter CLI — Technical Documentation

This document provides a technical reference for **Rekeens Flutter CLI (`rekeens`)**, including architectural standards, command references, configuration options, code generator specifications, and custom template extensibility.

A runnable example that drives every generator through the public API and prints the resulting project tree is available in [`example/main.dart`](example/main.dart) (see [`example/README.md`](example/README.md)).

---

## Table of Contents

1. [Architecture Overview](#1-architecture-overview)
   - [Feature-First Clean Architecture](#feature-first-clean-architecture)
   - [Directory Structure](#directory-structure)
   - [Layer Responsibilities](#layer-responsibilities)
2. [Installation & Setup](#2-installation--setup)
   - [Prerequisites](#prerequisites)
   - [Global Activation](#global-activation)
   - [PATH Configuration](#path-configuration)
   - [Diagnostics (`doctor`)](#diagnostics-doctor)
3. [Project Scaffolding (`create`)](#3-project-scaffolding-create)
   - [Creation Modes](#creation-modes)
   - [Presets Specification](#presets-specification)
   - [CLI Flags & Options Reference](#cli-flags--options-reference)
4. [Component Generators (`generate` / `g`)](#4-component-generators-generate--g)
   - [Feature Generator](#feature-generator)
   - [Screen Generator](#screen-generator)
   - [Model Generator & Field Type System](#model-generator--field-type-system)
   - [Repository Generator](#repository-generator)
   - [Service Generator](#service-generator)
   - [Provider / Cubit Generator](#provider--cubit-generator)
   - [Entity Generator](#entity-generator)
   - [Use Case Generator](#use-case-generator)
   - [Datasource Generator](#datasource-generator)
   - [Common Generator Flags](#common-generator-flags)
   - [Hooks](#hooks)
5. [Tutorial: Building a Feature](#5-tutorial-building-a-feature)
   - [Create the Project](#51-create-the-project)
   - [Generate the Components](#52-generate-the-components)
   - [Inspect the Generated Output](#53-inspect-the-generated-output)
   - [Wire the Generated Layers](#54-wire-the-generated-layers)
   - [Analyze, Test, and Run](#55-analyze-test-and-run)
6. [Listing System (`list`)](#6-listing-system-list)
7. [Configuration Management (`rekeens.yaml`)](#7-configuration-management-rekeensyaml)
   - [Schema Specification](#schema-specification)
   - [Resolution Precedence](#resolution-precedence)
   - [Initializing Configuration (`config init`)](#initializing-configuration-config-init)
8. [Custom Template System](#8-custom-template-system)
   - [Template Resolution Hierarchy](#template-resolution-hierarchy)
   - [Template Variables](#template-variables)
9. [CI/CD Integration](#9-cicd-integration)
10. [Troubleshooting & FAQ](#10-troubleshooting--faq)
11. [Development & Contributing](#11-development--contributing)

---

## 1. Architecture Overview

### Feature-First Clean Architecture

Rekeens organizes applications using a **Feature-First / Clean Architecture** approach. Code is grouped by business domains in `lib/features/<feature_name>/` rather than flat technical layers at the project root.

Benefits:
- **High Cohesion**: Files associated with a single domain feature are kept together.
- **Scalability**: Modules can be developed, maintained, or replaced independently.
- **Testability**: Clear boundaries between presentation (`presentation`), domain rules (`domain`), and data access (`data`).

### Directory Structure

```text
lib/
├── app/                  # Application initialization, root routing & design system
│   ├── app.dart          # Root widget configuring MaterialApp, theme & l10n
│   ├── router.dart       # GoRouter config (with ShellRoute example) / simple AppRouter route constants
│   └── theme/            # Design system tokens (seed-driven colors, full TextTheme)
│       ├── app_colors.dart       # Semantic color tokens (brand, surfaces, outlines) from seed_color
│       ├── app_theme.dart        # light/dark ThemeData from AppColors + AppTypography
│       └── app_typography.dart   # Complete Material 3 TextTheme with optional font_family
│
├── core/                 # Shared cross-cutting infrastructure
│   ├── config/           # App flavors, environments & remote configs
│   ├── constants/        # Global constants, API endpoints & keys
│   ├── errors/           # Failure models, exceptions & error mappers
│   │   ├── failure.dart          # Sealed Failure (Server/Client/Network/Cache/Unknown)
│   │   ├── result.dart           # Result<T> sealed class (Success / FailureResult)
│   │   └── exception_to_failure_mapper.dart  # ApiException → Failure (when networking enabled)
│   ├── extensions/       # Dart extension utilities
│   ├── network/          # HTTP client instance (Dio / Http), interceptors
│   │   ├── network_config.dart  # BaseUrl, timeouts, headers, token provider
│   │   ├── api_exception.dart   # Typed ApiException (message, statusCode, body)
│   │   └── <dio_client|http_client>.dart  # Client w/ auth + log + error handling
│   ├── storage/          # Local key-value storage & cache adapters
│   │   ├── key_value_storage.dart          # Abstract KeyValueStorage interface
│   │   └── <shared_preferences_storage|secure_storage>.dart  # Implementation
│   └── utils/            # General-purpose helper functions
│
├── features/             # Business modules (Domain-Driven boundaries)
│   └── <feature_name>/
│       ├── data/         # Data layer: Remote/Local sources, models, repository impls
│       │   ├── datasources/
│       │   ├── models/
│       │   ├── repositories/
│       │   └── services/
│       ├── domain/       # Domain layer: Entities, repository interfaces, use cases
│       │   ├── entities/
│       │   ├── repositories/
│       │   └── usecases/
│       └── presentation/ # UI layer: State controllers, screens & local widgets
│           ├── pages/
│           ├── providers/ # Riverpod StateNotifiers or BLoC Cubits
│           └── widgets/
│
├── shared/               # Reusable presentation components & design primitives
│   ├── components/
│   └── widgets/
│
├── l10n/                 # Localization catalogs (.arb files when l10n is enabled)
│   ├── app_en.arb
│   └── app_localizations.dart
│
└── main.dart             # Entrypoint with root state management wrappers
```

### Layer Responsibilities

| Layer | Responsibility | Dependencies |
| :--- | :--- | :--- |
| **`domain`** | Pure Dart business logic (Entities, Use Cases, Repository Contracts). | Independent of Flutter SDK and third-party packages. |
| **`data`** | Implements repository interfaces, handles HTTP requests and local caching/serialization. | Depends on `domain` and external libraries. |
| **`presentation`** | UI rendering (Screens, Widgets) and state management (Riverpod / BLoC). | Depends on `domain`. |
| **`core`** | Shared utilities, network clients, error models, and app configurations. | Independent of features. |
| **`app`** | App-level entrypoint, global navigation, and theme definitions. | Depends on `core`, `features`, and `shared`. |

---

## 2. Installation & Setup

### Prerequisites

- **Dart SDK**: `>=3.12.0 <4.0.0`
- **Flutter SDK**: `>= 3.0.0`
- **Git**: `>= 2.x`

### Global Activation

Activate the CLI globally using Dart pub:

```bash
dart pub global activate rekeens_flutter_cli
```

### PATH Configuration

Ensure Dart's global pub cache binary directory is in your environment `PATH`:

- **macOS / Linux**:
  ```bash
  export PATH="$PATH":"$HOME/.pub-cache/bin"
  ```
  *(Add to `~/.zshrc`, `~/.bashrc`, or shell profile)*

- **Windows**:
  Ensure `%LOCALAPPDATA%\Pub\Cache\bin` is added to your User `PATH` environment variable.

### Diagnostics (`doctor`)

Verify that development tools and environment dependencies are available:

```bash
rekeens doctor
```

Checks executed:
- **Core (Required)**: `Dart SDK`, `Flutter SDK`, `Git`.
- **Optional**: `Android SDK` (`ANDROID_HOME` / `ANDROID_SDK_ROOT`), `Xcode` (macOS), `Google Chrome` (Web).

---

## 3. Project Scaffolding (`create`)

```bash
rekeens create <project_name> [options]
```

Project names must conform to Dart package naming rules: lower_snake_case starting with a letter or underscore.

### Creation Modes

#### 1. Interactive Mode
Running `rekeens create <project_name>` without options launches an interactive prompt.

#### 2. Preset Mode
Bootstraps a project using a predefined architecture profile:

```bash
rekeens create my_app --preset=mobile
```

#### 3. Headless / Flags Mode
Explicitly supply options for non-interactive execution (e.g., CI/CD scripts):

```bash
rekeens create my_app \
  --platforms=android,ios,web \
  --state-management=riverpod \
  --router=go_router \
  --networking=dio \
  --localization \
  --theme=material3 \
  --codegen
```

### Presets Specification

| Preset | Target Platforms | State Mgmt | Router | Network | Storage | Localization | Theme | Seed Color | Font | Codegen |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **`minimal`** | `android, ios` | `none` | `none` | `none` | `none` | `false` | `material3` | `0xFF2196F3` | — | `false` |
| **`mobile`** | `android, ios` | `riverpod` | `go_router` | `dio` | `shared_preferences` | `true` | `material3` | `0xFF6750A4` | — | `false` |
| **`full`** | `android, ios, windows, linux, macos, web` | `riverpod` | `go_router` | `dio` | `secure_storage` | `true` | `material3` | `0xFF6750A4` | `Roboto` | `true` |

### CLI Flags & Options Reference

| Flag / Option | Allowed Values | Default | Description |
| :--- | :--- | :--- | :--- |
| `--preset` | `minimal`, `mobile`, `full` | &mdash; | Uses a preset profile |
| `--platforms` | `android,ios,windows,linux,macos,web` | `android,ios,windows,linux` | Comma-separated list of target platforms |
| `--architecture` | `feature-first` | `feature-first` | Project architecture type. **Supported values:** `feature-first` (currently the only option). Other architecture patterns are on the roadmap. |
| `--state-management` | `riverpod`, `bloc`, `none` | `riverpod` | State management solution |
| `--router` | `go_router`, `none` | `go_router` | Application router |
| `--networking` | `dio`, `http`, `none` | `dio` | HTTP client library and `core/network` scaffolding (client, `network_config.dart`, `api_exception.dart` with auth/log/error handling) |
| `--storage` | `shared_preferences`, `secure_storage`, `none` | `shared_preferences` | Local key-value storage and `core/storage` scaffolding (`key_value_storage.dart` interface + implementation) |
| `--localization` | `--localization`, `--no-localization` | `false` *(Prompt: `true`)* | Enables Flutter `gen-l10n` & `intl` |
| `--theme` | `material3`, `material2` | `material3` | Theme system |
| `--seed-color` | hex string (e.g. `0xFF2196F3`, `#2196F3`) | `0xFF2196F3` | Seed color for `ColorScheme.fromSeed` — drives `AppColors.seedColor` |
| `--font-family` | string (e.g. `Roboto`) | `''` (system default) | Font family applied to all `AppTypography` `TextTheme` styles |
| `--codegen` | `--codegen`, `--no-codegen` | `false` | Adds `build_runner`, `freezed`, `json_serializable` |
| `--pin-versions` | `--pin-versions`, `--no-pin-versions` | `false` | Pins dependency versions with `flutter pub add --exact` for reproducible installs |
| `-n, --dry-run` | Flag | `false` | Previews actions without creating files |
| `--hooks` | `--hooks`, `--no-hooks` | `true` | Runs `before_create` / `after_create` hooks from `rekeens.yaml` (see [Hooks](#hooks)) |
| `-v, --verbose` | Flag | `false` | Enables verbose diagnostic output |

---

## 4. Component Generators (`generate` / `g`)

The generator command scaffolds domain elements into an existing Flutter project.

```bash
rekeens generate <type> <feature_name> [args] [options]
# Alias:
rekeens g <type> <feature_name> [args] [options]
```

### Feature Generator

Scaffolds a new feature directory structure with `data/`, `domain/`, and `presentation/` layers and a starter page. When `lib/app/router.dart` is in the recognized route-list shape, it adds a `GoRoute` (or route constant for non-go_router projects) for the feature's page.

```bash
rekeens g feature authentication
# Creates: lib/features/authentication/...
# Adds route: /authentication -> AuthenticationPage
```

### Screen Generator

Creates a screen page widget inside `lib/features/<feature>/presentation/pages/`. When `lib/app/router.dart` is in the recognized route-list shape, it adds a nested route.

```bash
rekeens g screen authentication login
# Output: lib/features/authentication/presentation/pages/login_screen.dart
# Adds route: /authentication/login -> LoginScreen
```

Route auto-generation is idempotent — running the same generator twice will not duplicate the route entry. If `router.dart` does not exist, the updater logs a warning and skips.

In v0.28.1, automatic insertion expects a multi-line `GoRouter` route list. Because `rekeens create` formats the initial single-route list onto one line, the updater can add the page imports without inserting the `GoRoute` entries while still logging the route as added. Inspect `lib/app/router.dart` after generation; the tutorial's [Routes and navigation](#routes-and-navigation) example shows the expected entries.

### Model Generator & Field Type System

Creates an immutable model class with a `const` constructor, typed fields, `fromJson` factory, and `toJson` serialization.

```bash
rekeens g model profile user \
  id:string \
  name:string \
  email:string? \
  age:int \
  score:double? \
  isVerified:bool \
  roles:string[] \
  registeredAt:datetime \
  address:AddressModel? \
  orders:List<OrderModel> \
  status:enum OrderStatus \
  metadata:Map<String, dynamic>
```

#### Supported Field Syntax & Type Mapping

| CLI Type | Dart Canonical Type | Nullable CLI Syntax | Dart Nullable Type | Auto-import |
| :--- | :--- | :--- | :--- | :--- |
| `string`, `String` | `String` | `string?` | `String?` | — |
| `int` | `int` | `int?` | `int?` | — |
| `double` | `double` | `double?` | `double?` | — |
| `bool` | `bool` | `bool?` | `bool?` | — |
| `datetime`, `date`, `DateTime` | `DateTime` | `datetime?` | `DateTime?` | — |
| `string[]`, `List<String>` | `List<String>` | `string[]?` | `List<String>?` | — |
| `int[]`, `List<int>` | `List<int>` | `int[]?` | `List<int>?` | — |
| `double[]`, `List<double>` | `List<double>` | `double[]?` | `List<double>?` | — |
| `bool[]`, `List<bool>` | `List<bool>` | `bool[]?` | `List<bool>?` | — |
| `Map<String, dynamic>` | `Map<String, dynamic>` | `Map<String, dynamic>?` | `Map<String, dynamic>?` | — |
| `AddressModel` (PascalCase) | `AddressModel` | `AddressModel?` | `AddressModel?` | `import 'address_model.dart';` |
| `List<OrderModel>` | `List<OrderModel>` | `List<OrderModel>?` | `List<OrderModel>?` | `import 'order_model.dart';` |
| `enum OrderStatus` | `OrderStatus` | `enum OrderStatus?` | `OrderStatus?` | `import 'order_status.dart';` |

**Nested custom models** (`AddressModel`, `List<OrderModel>`) — the generator emits a relative `import` at the top of the file and calls `Model.fromJson(...)` / `.toJson()` in the serialization methods. The imported file is expected to exist in the same `models/` directory (generate it separately with `rekeens g model`).

**Enums** (`enum OrderStatus`) — the generator emits a relative `import` and uses `OrderStatus.values.byName(json[...] as String)` for deserialization and `.name` for serialization. The enum file is expected to exist in the same `models/` directory.

**`Map<String, dynamic>`** — for arbitrary JSON payloads; serialized as-is via `Map<String, dynamic>.from(...)`.

Imports are deduplicated: referencing the same custom type multiple times produces only one import line.

#### Updating an Existing Model (`--add-field` / `--remove-field`)

Existing models can be updated without editing the file by hand. When `--add-field` or `--remove-field` is passed, the generator parses the current field declarations from `<model>_model.dart`, applies the changes, and regenerates the file:

```bash
# Add one or more fields
rekeens g model profile user --add-field phone:string --add-field age:int?

# Remove fields
rekeens g model profile user --remove-field age

# Combine both in a single call (removals are applied before additions,
# so re-adding a removed name works as a type change)
rekeens g model profile user --add-field email:string --remove-field phone

# Preview without writing
rekeens g model profile user --add-field email:string --dry-run
```

Behavior notes:

- The model must already exist (create it with `rekeens g model <feature> <name>` first); the test stub is left untouched.
- `--add-field` with a name that already exists fails with an error — remove the field first or pick another name.
- `--remove-field` with an unknown name fails and lists the existing fields.
- Removing all fields is not allowed; a model must keep at least one field.
- All supported field types (see table above) are recognized when re-parsing, including nested custom models, enums, and `Map<String, dynamic>`.

### Repository Generator

Splits the repository across Clean Architecture layers: the abstract interface
is created in `lib/features/<feature>/domain/repositories/` and the concrete
implementation in `lib/features/<feature>/data/repositories/`. The
implementation imports the interface via a relative path.

```bash
rekeens g repository profile user
# Output:
#   lib/features/profile/domain/repositories/user_repository.dart        (interface)
#   lib/features/profile/data/repositories/user_repository_impl.dart     (implementation)
```

### Service Generator

Creates a service or API client class inside `lib/features/<feature>/data/services/`.

```bash
rekeens g service authentication auth_api
# Output: lib/features/authentication/data/services/auth_api_service.dart
```

### Provider / Cubit Generator

Generates state management controllers in `lib/features/<feature>/presentation/providers/`.

The CLI automatically detects the active state management package from `pubspec.yaml`:
- If `flutter_bloc` is detected: Generates `<name>_cubit.dart` and `<name>_state.dart` (sealed state with `Initial` and `Loading` variants, `emit` example in `doSomething`).
- If `flutter_riverpod` is detected: Generates `<name>_provider.dart` and `<name>_state.dart` — a `StateNotifierProvider` backed by a `StateNotifier<<Name>State>` with a `count`/`isLoading` state class and a `doSomething` method that increments the count.

```bash
rekeens g provider authentication auth
```

### Entity Generator

Creates a domain entity inside `lib/features/<feature>/domain/entities/`. Entities are
plain Dart classes with value equality (`==`/`hashCode`) and a `const` constructor —
no JSON serialization, no external dependencies.

```bash
rekeens g entity profile user
# Output: lib/features/profile/domain/entities/user_entity.dart
```

### Use Case Generator

Creates a domain use case inside `lib/features/<feature>/domain/usecases/`. The use case
exposes a `call(Params)` method and a matching `<Name>Params` class, following the
canonical Clean Architecture use case pattern.

```bash
rekeens g usecase auth login
# Output: lib/features/auth/domain/usecases/login_usecase.dart
```

### Datasource Generator

Creates a data source inside `lib/features/<feature>/data/datasources/`. The datasource
is split into an abstract interface (`<name>_datasource.dart`) and a concrete HTTP
implementation (`<name>_datasource_impl.dart`) using `dart:io` `HttpClient`. The
interface declares `fetchData()` and `postData()` methods; the implementation makes
HTTP requests to `https://api.example.com/<name>` and handles JSON encoding/decoding.

```bash
rekeens g datasource auth user_api
# Output:
#   lib/features/auth/data/datasources/user_api_datasource.dart      (interface)
#   lib/features/auth/data/datasources/user_api_datasource_impl.dart (implementation)
```

### Common Generator Flags

- `-f, --force`: Overwrite existing files if they already exist.
- `-n, --dry-run`: Preview planned file generations in the console without writing to disk.
- `--tests` (default) / `--no-tests`: Generate unit/widget test stubs alongside the component. Test files are placed under `test/features/<feature>/...` mirroring the `lib/` structure. Use `--no-tests` to skip test generation.
- `--hooks` (default) / `--no-hooks`: Run before/after generate hooks defined in `rekeens.yaml` (see [Hooks](#hooks)).

### Hooks

`rekeens.yaml` supports a `hooks` section that runs shell commands before and after `rekeens create` and `rekeens generate` invocations. This is useful for auto-formatting generated code, running analysis, updating DI registrations, or any other lifecycle automation.

Each hook entry is either a **plain string** (runs for all generator types) or a **map** with three fields:

| Field | Required | Description |
|:---|:---|:---|
| `run` | yes | Shell command to execute (via `sh -c` on Linux/macOS, `cmd /c` on Windows) |
| `when` | no | List of generator types that trigger this hook (e.g. `[model, entity]`). Omit to run for all types. Create hooks use the type `create`. |
| `description` | no | Human-readable label shown in logs |

```yaml
hooks:
  before_create:
    - echo "Starting project creation"
  after_create:
    - echo "Project created"
  before_generate:
    - echo "Starting generation"
  after_generate:
    - run: dart format lib/
      when: [model, entity, usecase]
      description: Format generated Dart files
    - run: dart analyze lib/
      description: Static analysis after generation
```

**Environment variables** passed to every hook:

| Variable | Example | Description |
|:---|:---|:---|
| `REKEENS_GENERATOR_TYPE` | `model` | The generator type (`feature`, `screen`, `model`, `repository`, `service`, `provider`, `entity`, `usecase`, `datasource`, `test`); `create` for project creation hooks |
| `REKEENS_FEATURE_NAME` | `auth` | The feature name argument for generation; the project name for creation hooks |
| `REKEENS_ENTITY_NAME` | `user` | The entity/model/screen/etc. name (if provided) |
| `REKEENS_PROJECT_NAME` | `my_app` | The project name (creation hooks only) |

**Behavior**:
- Generate hooks run in the project's working directory (where `rekeens.yaml` is located).
- `before_create` hooks run in the directory from which `rekeens create` is invoked (the target project's parent directory), because the project directory does not exist yet.
- `after_create` hooks run in the newly created project directory.
- Create hook definitions are loaded before creation through the same `rekeens.yaml` resolution chain as other config (local → home directory); the already-loaded `after_create` definitions then execute inside the new project.
- `--dry-run` skips hook execution and logs what would have run.
- `--no-hooks` disables hooks entirely for that invocation.
- A hook with a non-zero exit code stops the pipeline and throws an exception. If a `before_create` hook fails, scaffolding is not started; likewise, after-generate hooks won't run if a before-generate hook fails.

### Generated Test Stubs

By default, every generator also creates a test file with basic checks:

| Generator | Test file | Test type | Example assertions |
|:---|:---|:---|:---|
| `feature` | `test/features/<f>/presentation/pages/<f>_page_test.dart` | widget | renders without throwing |
| `screen` | `test/features/<f>/presentation/pages/<s>_screen_test.dart` | widget | AppBar title, body text |
| `model` | `test/features/<f>/data/models/<m>_model_test.dart` | unit | constructor equality, `fromJson`, `toJson`, round-trip |
| `repository` | `test/features/<f>/data/repositories/<r>_repository_test.dart` | unit | `getItems` returns empty list |
| `service` | `test/features/<f>/data/services/<s>_service_test.dart` | unit | `performAction` completes |
| `provider` (riverpod) | `test/features/<f>/presentation/providers/<p>_provider_test.dart` | unit | initial state `count=0`/`isLoading=false`, `doSomething` increments count |
| `cubit` (bloc) | `test/features/<f>/presentation/providers/<p>_cubit_test.dart` | unit | `blocTest` initial state |
| `entity` | `test/features/<f>/domain/entities/<e>_entity_test.dart` | unit | value equality by `id` |
| `usecase` | `test/features/<f>/domain/usecases/<u>_usecase_test.dart` | unit | `call` returns injected params, null fallback |
| `datasource` | `test/features/<f>/data/datasources/<d>_datasource_test.dart` | unit | `fetchData` decodes JSON, throws on non-200, `postData` completes on 201 |

Test stubs use `package:{{project_name}}/...` imports resolved from `pubspec.yaml`'s `name:` field. Templates live under `templates/tests/` as a separate category from `templates/features/`.

---

## 5. Tutorial: Building a Feature

This tutorial builds a read-only `products` feature in a new `catalog_app`. It starts with the `full` preset (Riverpod, go_router, Dio), uses every generator, and wires the generated components into a screen that loads products from the public DummyJSON endpoint at `https://dummyjson.com/products`.

The generators produce independent starter implementations; they do not infer an API schema or dependency-injection graph. The generated output shown below is exact for v0.28.1. The wiring files are application-specific replacements, not additional generator output.

### 5.1 Create the Project

```bash
rekeens create catalog_app --preset=full
cd catalog_app
```

The `full` preset selects the `android`, `ios`, `windows`, `linux`, `macos`, and `web` platforms; Riverpod; go_router; Dio; secure storage; localization; Material 3; the Roboto font family; and codegen dependencies.

The preset's `codegen` option adds `build_runner`, `freezed`, and `json_serializable` as dev dependencies. The v0.28.1 model template uses handwritten `fromJson`/`toJson` serialization and no `part` files, so this tutorial does not require a `build_runner` run.

### 5.2 Generate the Components

Run these commands from the `catalog_app` project root. `--no-tests` is used for components whose placeholder implementations this tutorial replaces; the standalone test generator is demonstrated at the end.

```bash
rekeens g feature products --no-tests
rekeens g entity products product --no-tests
rekeens g model products product id:int name:string --no-tests
rekeens g model products product \
  --add-field price:double? \
  --add-field thumbnail:string? \
  --add-field rating:double?
rekeens g datasource products products \
  --base-url=https://dummyjson.com \
  --no-tests
rekeens g repository products product --no-tests
rekeens g usecase products get_products --no-tests
rekeens g service products product_api --no-tests
rekeens g provider products product_list --no-tests
rekeens g screen products product_list --no-tests
rekeens g test model products product
```

There is no `--fields` option in v0.28.1. Initial model fields are positional `name:type` arguments. `--add-field` and `--remove-field` are update-mode options and cannot be combined with positional fields in the same command.

The resulting feature structure is:

```text
lib/features/products/
├── data/
│   ├── datasources/
│   │   ├── products_datasource.dart
│   │   └── products_datasource_impl.dart
│   ├── models/
│   │   └── product_model.dart
│   ├── repositories/
│   │   └── product_repository_impl.dart
│   └── services/
│       └── product_api_service.dart
├── domain/
│   ├── entities/
│   │   └── product_entity.dart
│   ├── repositories/
│   │   └── product_repository.dart
│   └── usecases/
│       └── get_products_usecase.dart
└── presentation/
    ├── pages/
    │   ├── product_list_screen.dart
    │   └── products_page.dart
    ├── providers/
    │   ├── product_list_provider.dart
    │   └── product_list_state.dart
    └── widgets/
```

The standalone test command creates `test/features/products/data/models/product_model_test.dart`. The feature and screen generators also attempt to register `/products` and `/products/product_list` in `lib/app/router.dart`; verify those entries as described in [Wire the Generated Layers](#54-wire-the-generated-layers).

### 5.3 Inspect the Generated Output

After the two model commands, `lib/features/products/data/models/product_model.dart` contains:

```dart
class ProductModel {
  final int id;
  final String name;
  final double? price;
  final String? thumbnail;
  final double? rating;

  const ProductModel({
    required this.id,
    required this.name,
    this.price,
    this.thumbnail,
    this.rating,
  });

  factory ProductModel.fromJson(Map<String, dynamic> json) {
    return ProductModel(
      id: json['id'] as int,
      name: json['name'] as String,
      price: (json['price'] as num?)?.toDouble(),
      thumbnail: json['thumbnail'] as String?,
      rating: (json['rating'] as num?)?.toDouble(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'price': price,
      'thumbnail': thumbnail,
      'rating': rating,
    };
  }
}
```

The generated datasource interface in `lib/features/products/data/datasources/products_datasource.dart` is intentionally small:

```dart
abstract class ProductsDataSource {
  Future<Map<String, dynamic>> fetchData();
  Future<void> postData(Map<String, dynamic> data);
}
```

Although the project uses Dio, the v0.28.1 datasource implementation template is self-contained `dart:io` `HttpClient` code and does not consume `lib/core/network/dio_client.dart`. The wiring below keeps the generated datasource interface but replaces its implementation so transport flows through `ProductApiService` and the generated `DioClient`.

### 5.4 Wire the Generated Layers

Replace the contents of the following generated files. The file paths remain unchanged.

#### Domain contracts

`lib/features/products/domain/entities/product_entity.dart`:

```dart
class ProductEntity {
  const ProductEntity({
    required this.id,
    required this.name,
    this.price,
    this.thumbnail,
    this.rating,
  });

  final int id;
  final String name;
  final double? price;
  final String? thumbnail;
  final double? rating;

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is ProductEntity && other.id == id;

  @override
  int get hashCode => id.hashCode;
}
```

`lib/features/products/domain/repositories/product_repository.dart`:

```dart
import '../entities/product_entity.dart';

abstract class ProductRepository {
  Future<List<ProductEntity>> getProducts();
}
```

`lib/features/products/domain/usecases/get_products_usecase.dart`:

```dart
import '../entities/product_entity.dart';
import '../repositories/product_repository.dart';

class GetProductsUseCase {
  const GetProductsUseCase(this._repository);

  final ProductRepository _repository;

  Future<List<ProductEntity>> call() {
    return _repository.getProducts();
  }
}
```

#### Data implementation

`lib/features/products/data/services/product_api_service.dart`:

```dart
import '../../../../core/network/dio_client.dart';

class ProductApiService {
  ProductApiService(this._client);

  final DioClient _client;

  Future<Map<String, dynamic>> fetchProducts({int limit = 20}) {
    return _client.get<Map<String, dynamic>>(
      '/products',
      query: <String, dynamic>{'limit': limit},
    );
  }

  Future<void> addProduct(Map<String, dynamic> data) async {
    await _client.post<Map<String, dynamic>>('/products/add', body: data);
  }
}
```

`lib/features/products/data/datasources/products_datasource_impl.dart`:

```dart
import '../services/product_api_service.dart';
import 'products_datasource.dart';

class ProductsDataSourceImpl implements ProductsDataSource {
  ProductsDataSourceImpl(this._service);

  final ProductApiService _service;

  @override
  Future<Map<String, dynamic>> fetchData() {
    return _service.fetchProducts();
  }

  @override
  Future<void> postData(Map<String, dynamic> data) {
    return _service.addProduct(data);
  }
}
```

`lib/features/products/data/repositories/product_repository_impl.dart`:

```dart
import '../../domain/entities/product_entity.dart';
import '../../domain/repositories/product_repository.dart';
import '../datasources/products_datasource.dart';
import '../models/product_model.dart';

class ProductRepositoryImpl implements ProductRepository {
  ProductRepositoryImpl(this._dataSource);

  final ProductsDataSource _dataSource;

  @override
  Future<List<ProductEntity>> getProducts() async {
    final response = await _dataSource.fetchData();
    final rawItems = response['products'];
    if (rawItems is! List<dynamic>) {
      return const <ProductEntity>[];
    }

    return rawItems.map((item) {
      final json = Map<String, dynamic>.from(item as Map<String, dynamic>);
      // DummyJSON calls the display name field "title"; ProductModel uses "name".
      json['name'] = json['title'] ?? json['name'];
      final model = ProductModel.fromJson(json);
      return ProductEntity(
        id: model.id,
        name: model.name,
        price: model.price,
        thumbnail: model.thumbnail,
        rating: model.rating,
      );
    }).toList();
  }
}
```

The request path is now:

`ProductListScreen` → `productListProvider` → `GetProductsUseCase` → `ProductRepository` → `ProductsDataSource` → `ProductApiService` → `DioClient`.

#### Presentation state and provider

`lib/features/products/presentation/providers/product_list_state.dart`:

```dart
import '../../domain/entities/product_entity.dart';

class ProductListState {
  const ProductListState({
    this.products = const [],
    this.isLoading = false,
    this.errorMessage,
  });

  final List<ProductEntity> products;
  final bool isLoading;
  final String? errorMessage;
}
```

`lib/features/products/presentation/providers/product_list_provider.dart`:

```dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../../../../core/network/dio_client.dart';
import '../../../../core/network/network_config.dart';
import '../../data/datasources/products_datasource.dart';
import '../../data/datasources/products_datasource_impl.dart';
import '../../data/repositories/product_repository_impl.dart';
import '../../data/services/product_api_service.dart';
import '../../domain/repositories/product_repository.dart';
import '../../domain/usecases/get_products_usecase.dart';
import 'product_list_state.dart';

final dioClientProvider = Provider<DioClient>((ref) {
  return DioClient(const NetworkConfig(baseUrl: 'https://dummyjson.com'));
});

final productApiServiceProvider = Provider<ProductApiService>((ref) {
  return ProductApiService(ref.watch(dioClientProvider));
});

final productsDataSourceProvider = Provider<ProductsDataSource>((ref) {
  return ProductsDataSourceImpl(ref.watch(productApiServiceProvider));
});

final productRepositoryProvider = Provider<ProductRepository>((ref) {
  return ProductRepositoryImpl(ref.watch(productsDataSourceProvider));
});

final getProductsUseCaseProvider = Provider<GetProductsUseCase>((ref) {
  return GetProductsUseCase(ref.watch(productRepositoryProvider));
});

final productListProvider =
    StateNotifierProvider<ProductListNotifier, ProductListState>((ref) {
      return ProductListNotifier(ref.watch(getProductsUseCaseProvider));
    });

class ProductListNotifier extends StateNotifier<ProductListState> {
  ProductListNotifier(this._getProducts) : super(const ProductListState());

  final GetProductsUseCase _getProducts;

  Future<void> loadProducts() async {
    state = const ProductListState(isLoading: true);
    try {
      final products = await _getProducts();
      state = ProductListState(products: products);
    } catch (error) {
      state = ProductListState(errorMessage: error.toString());
    }
  }
}
```

The v0.28.1 provider template uses `StateNotifierProvider`. In Riverpod 3.x that API is exported by `package:flutter_riverpod/legacy.dart`, which is why the wiring includes that import. Projects pinned to Riverpod 2.x already export it from `package:flutter_riverpod/flutter_riverpod.dart` and should omit the legacy import.

#### Screen

`lib/features/products/presentation/pages/product_list_screen.dart`:

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/product_list_provider.dart';
import '../providers/product_list_state.dart';

class ProductListScreen extends ConsumerStatefulWidget {
  const ProductListScreen({super.key});

  @override
  ConsumerState<ProductListScreen> createState() => _ProductListScreenState();
}

class _ProductListScreenState extends ConsumerState<ProductListScreen> {
  @override
  void initState() {
    super.initState();
    Future<void>.microtask(
      () => ref.read(productListProvider.notifier).loadProducts(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(productListProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Products')),
      body: _buildBody(state),
    );
  }

  Widget _buildBody(ProductListState state) {
    if (state.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    final errorMessage = state.errorMessage;
    if (errorMessage != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(errorMessage, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () =>
                  ref.read(productListProvider.notifier).loadProducts(),
              child: const Text('Retry'),
            ),
          ],
        ),
      );
    }

    if (state.products.isEmpty) {
      return const Center(child: Text('No products found.'));
    }

    return RefreshIndicator(
      onRefresh: () => ref.read(productListProvider.notifier).loadProducts(),
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: state.products.length,
        itemBuilder: (context, index) {
          final product = state.products[index];
          final price = product.price;
          final thumbnail = product.thumbnail;

          return ListTile(
            leading: thumbnail == null
                ? null
                : Image.network(
                    thumbnail,
                    width: 48,
                    height: 48,
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) =>
                        const Icon(Icons.image_not_supported_outlined),
                  ),
            title: Text(product.name),
            subtitle: Text(
              'Rating: ${product.rating?.toStringAsFixed(1) ?? '-'}',
            ),
            trailing: price == null
                ? null
                : Text('\$${price.toStringAsFixed(2)}'),
          );
        },
      ),
    );
  }
}
```

#### Routes and navigation

In v0.28.1, inspect `lib/app/router.dart` after running the feature and screen generators. `rekeens create` formats the initial route list onto one line; in that state the route updater can add the screen imports without inserting the corresponding `GoRoute` entries, even though it logs the route as added. Ensure the file contains both routes, for example:

```dart
import 'package:go_router/go_router.dart';

import '../features/home/presentation/pages/home_page.dart';
import '../features/products/presentation/pages/product_list_screen.dart';
import '../features/products/presentation/pages/products_page.dart';

final appRouter = GoRouter(
  routes: [
    GoRoute(path: '/', builder: (context, state) => const HomePage()),
    GoRoute(
      path: '/products',
      builder: (context, state) => const ProductsPage(),
    ),
    GoRoute(
      path: '/products/product_list',
      builder: (context, state) => const ProductListScreen(),
    ),
  ],
);
```

Finally, make the generated home page navigate to the new screen. Replace `lib/features/home/presentation/pages/home_page.dart` with:

```dart
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('catalog_app')),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Welcome to catalog_app'),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => context.go('/products/product_list'),
              child: const Text('Open products'),
            ),
          ],
        ),
      ),
    );
  }
}
```

Keeping the `Welcome to catalog_app` text also keeps the scaffolded `test/widget_test.dart` assertion valid.

### 5.5 Analyze, Test, and Run

Format and verify the project:

```bash
dart format lib test
flutter analyze
flutter test
flutter run
```

`flutter test` runs the standalone generated model test at `test/features/products/data/models/product_model_test.dart` and the scaffolded `test/widget_test.dart`. The model test remains valid because `id` and `name` are the only required constructor fields; the fields added with `--add-field` are nullable.

When the application starts, select **Open products**. The screen shows a loading indicator, performs the GET request, renders the first 20 products, supports pull-to-refresh, and shows a retry action if the request fails.

If `--no-tests` is omitted during component generation, the additional generated test stubs target the original placeholder APIs (`getItems`, `performAction`, `doSomething`, and the placeholder screen text). Update those tests after replacing the implementations.

No `build_runner` step is required for the code in this tutorial. If you later introduce Freezed or `json_serializable` annotations, run:

```bash
dart run build_runner build --delete-conflicting-outputs
```

---

## 6. Listing System (`list`)

To inspect all available presets, generators, and syntax examples directly in the CLI:

```bash
rekeens list
```

---

## 7. Configuration Management (`rekeens.yaml`)

Project or global defaults can be declared in a `rekeens.yaml` file to standardize project configuration.

### Schema Specification

```yaml
defaults:
  platforms:
    - android
    - ios
    - windows
    - linux
  architecture: feature-first
  state_management: riverpod
  router: go_router
  networking: dio
  storage: shared_preferences
  localization: true
  theme: material3
  seed_color: 0xFF6750A4
  font_family: Roboto
  codegen: false
  pin_versions: false

# Optional: custom analysis_options.yaml for generated projects.
# When present, rekeens create writes this section verbatim to
# analysis_options.yaml in the project root, overriding the default
# generated by `flutter create`.
analysis_options:
  include: package:flutter_lints/flutter.yaml
  analyzer:
    language:
      strict-casts: true
      strict-raw-types: true
    errors:
      todo: ignore
  linter:
    rules:
      prefer_const_constructors: true
      prefer_const_declarations: true
      avoid_print: true
      require_trailing_commas: true
```

The `analysis_options` section is a top-level key (not under `defaults`). Its structure mirrors a standard Flutter `analysis_options.yaml` file. When `rekeens create` detects this section, it serializes the content to `analysis_options.yaml` in the generated project, replacing the default `flutter_lints` config from `flutter create`. If the section is absent, the default is left untouched.

#### Theme Customization (`seed_color` & `font_family`)

The `seed_color` and `font_family` keys under `defaults` control the design tokens generated into `lib/app/theme/`:

| Key | Type | Default | Description |
|-----|------|---------|-------------|
| `seed_color` | hex string | `0xFF2196F3` | Seed color for `ColorScheme.fromSeed`. Accepted formats: `0xFFRRGGBB`, `#RRGGBB`, `RRGGBB`, `0xAARRGGBB`. Drives `AppColors.seedColor` and both light/dark `ColorScheme` in `AppTheme`. |
| `font_family` | string | `''` (empty) | Font family name applied to every `TextStyle` in `AppTypography.textTheme`. Empty string = platform default. Example: `Roboto`, `Inter`. |

When `seed_color` is set, `AppColors` is generated with the hex value as `seedColor`, and `AppTheme` builds `ColorScheme.fromSeed(seedColor: AppColors.seedColor)` for both light and dark themes. When `font_family` is non-empty, `AppTypography` declares `static const String? fontFamily = '<value>'` and references it in all 15 Material 3 `TextTheme` styles.

### Resolution Precedence

When running commands, configuration options are merged and resolved in the following priority order:

1. **CLI Command-line Flags** (`--state-management=bloc`, etc.)
2. **Selected Preset** (`--preset=mobile`)
3. **Local Workspace Config** (`./rekeens.yaml`)
4. **Global User Config** (`~/.rekeens.yaml` / `%USERPROFILE%\rekeens.yaml`)
5. **Interactive Answers / Built-in Defaults**

### Initializing Configuration (`config init`)

Generate a default `rekeens.yaml` file in the current working directory:

```bash
rekeens config init
# Overwrite existing:
rekeens config init --force
```

---

## 8. Custom Template System

Rekeens supports custom template overrides. You can replace the default boilerplate templates with your own customized versions.

### Template Categories

| Category | Used by | Description |
|----------|---------|-------------|
| `base` | `rekeens create` | Project skeleton (directory structure, `home_page.dart`, theme files, READMEs) |
| `bootstrap` | `rekeens create` | Entry-point files rendered with selected options (`main.dart`, `app.dart`, `router.dart`, `app_cubit.dart`, `l10n.yaml`, `app_en.arb`) |
| `core` | `rekeens create` | Cross-cutting infrastructure rendered with selected options: `network_config.dart`, `api_exception.dart`, `dio_client.dart` / `http_client.dart` (when `--networking` is not `none`); `failure.dart`, `result.dart` (always); `exception_to_failure_mapper.dart` (when `--networking` is not `none`); `key_value_storage.dart` + `shared_preferences_storage.dart` / `secure_storage.dart` (when `--storage` is not `none`) |
| `features` | `rekeens generate *` | Feature-scoped generators (feature, screen, model, repository, service, provider, cubit) |
| `tests` | `rekeens generate *` | Test stub templates rendered alongside feature components (`feature`, `screen`, `model`, `repository`, `service`, `provider`, `cubit`) |

### Template Resolution Hierarchy

When scaffolding templates, Rekeens searches the following locations in order:

1. **Global User Templates**: `~/.rekeens/templates/<category>/<subPath>`
2. **Project Local Templates**: `./.rekeens/templates/<category>/<subPath>`
3. **Built-in Package Templates**

### Template File Extensions

Built-in templates whose placeholders make them invalid Dart source use the `.dart.tpl` extension. The renderer strips the trailing `.tpl` when writing generated files (for example, `app_typography.dart.tpl` becomes `app_typography.dart`). Templates that are already valid Dart may remain `.dart`; both forms are supported for built-in and override templates.

### Template Variables

Templates utilize double-curly-brace placeholders:
- `{{project_name}}` &mdash; Project identifier in snake_case.
- `{{feature_name}}` &mdash; Feature name in snake_case.
- `{{class_name}}` &mdash; PascalCase representation of the target entity.
- `{{model_name}}`, `{{provider_name}}`, `{{screen_name}}`, `{{service_name}}`, `{{repository_name}}`.

### Conditional Blocks (bootstrap templates)

Bootstrap templates support conditional sections that are included or excluded based on the options selected during `rekeens create`:

- `{{#if <condition>}}...{{/if}}` &mdash; rendered only when `<condition>` is true.
- `{{#unless <condition>}}...{{/unless}}` &mdash; rendered only when `<condition>` is false.

Available conditions:

| Condition | True when |
|-----------|-----------|
| `riverpod` | `state_management == 'riverpod'` |
| `bloc` | `state_management == 'bloc'` |
| `none` | `state_management == 'none'` |
| `go_router` | `router == 'go_router'` |
| `material3` | `theme == 'material3'` |
| `l10n` | `localization == true` |

Example (`main.dart`):

```dart
import 'package:flutter/material.dart';
{{#if riverpod}}import 'package:flutter_riverpod/flutter_riverpod.dart';
{{/if}}import 'app/app.dart';

void main() {
{{#if riverpod}}  runApp(const ProviderScope(child: App()));
{{/if}}{{#if none}}  runApp(const App());
{{/if}}}
```

---

## 9. CI/CD Integration

The CLI is designed for non-interactive execution in automated build and scaffolding pipelines.

### Non-Interactive Project Creation

Always pass `--preset` or complete CLI flags together with project names in headless scripts:

```bash
# GitHub Actions / GitLab CI example step
- name: Scaffold Flutter App
  run: |
    dart pub global activate rekeens_flutter_cli
    rekeens create test_app --preset=full --no-verbose
```

### Automated Code Generation in Pipelines

When adding features in scripts, pass `--force` to prevent interactive prompts if target files exist:

```bash
rekeens g feature payments --force
rekeens g model payments transaction id:string amount:double status:string --force
```

---

## 10. Troubleshooting & FAQ

### 1. `rekeens: command not found`

**Cause:** Dart global pub cache `bin` directory is not present in system `PATH`.

**Resolution:**
- **Linux / macOS**: Add `export PATH="$PATH":"$HOME/.pub-cache/bin"` to `~/.bashrc` or `~/.zshrc`.
- **Windows**: Add `%LOCALAPPDATA%\Pub\Cache\bin` to the `Path` environment variable in User settings.

### 2. Route registration was skipped

**Cause:** `rekeens g feature` or `rekeens g screen` looks for `lib/app/router.dart`. If this file was moved or renamed, route auto-injection is skipped with a warning.

**Resolution:** Manually register the generated page in your router configuration or ensure `lib/app/router.dart` is present in the standard location.

### 3. Model generator import resolution

**Cause:** Using custom nested types (e.g. `user:UserModel`) produces `import 'user_model.dart';`.

**Resolution:** Ensure that `UserModel` is generated in the same feature's `data/models/` directory:
```bash
rekeens g model <feature> user [fields]
```

### 4. Overriding templates locally

**Cause:** Need team-specific headers or custom lint rules in all generated files.

**Resolution:** Place template files matching the relative directory structure in `./.rekeens/templates/` (project-scoped) or `~/.rekeens/templates/` (global-scoped).

---

## 11. Development & Contributing

### Running from Source

```bash
git clone https://github.com/igorsmoleac/rekeens_flutter_cli.git
cd rekeens_flutter_cli
dart pub get
dart run bin/rekeens_flutter_cli.dart doctor
```

### Testing & Code Quality

```bash
# Run unit and integration tests
dart test

# Format verification (lib/test/bin only — templates/ contain {{placeholders}}
# that are not valid Dart and cannot be formatted)
dart format --output=none --set-exit-if-changed lib test bin

# Static analysis
dart analyze --fatal-infos
```

CI runs two workflows on every push and pull request to `main`/`dev`:

- **`dart.yml`** — unit tests, format verification, and static analysis of the CLI itself.
- **`e2e_smoke.yml`** — end-to-end smoke test that activates the CLI globally, scaffolds a project for each preset (`minimal`, `mobile`, `full`) as a matrix, then runs `flutter analyze` and `flutter test` inside each generated project. This guards the templates against silent degradation when dependencies or templates are updated.

---

Developed by **Igor Smoleac** for **Rekeens** &bull; Released under the [MIT License](LICENSE).
