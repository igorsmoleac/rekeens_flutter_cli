# Rekeens Flutter CLI

<p align="center">
  <strong>Production-ready Flutter scaffolding and code generation tool.</strong><br>
  Built on Feature-First Clean Architecture, pre-configured state management (Riverpod / BLoC), typed models, and modular generators.
</p>

<p align="center">
  <a href="https://pub.dev/packages/rekeens_flutter_cli"><img src="https://img.shields.io/pub/v/rekeens_flutter_cli.svg" alt="Pub Version"></a>
  <a href="https://pub.dev/packages/rekeens_flutter_cli/score"><img src="https://img.shields.io/pub/points/rekeens_flutter_cli.svg" alt="Pub Points"></a>
  <a href="https://dart.dev"><img src="https://img.shields.io/badge/Dart-3.12+-blue.svg" alt="Dart SDK Version"></a>
  <a href="https://flutter.dev"><img src="https://img.shields.io/badge/Flutter-3.x-02569B.svg" alt="Flutter"></a>
  <a href="https://github.com/igorsmoleac/rekeens_flutter_cli/actions"><img src="https://img.shields.io/github/actions/workflow/status/igorsmoleac/rekeens_flutter_cli/dart.yml?branch=main" alt="CI Status"></a>
  <a href="https://github.com/igorsmoleac/rekeens_flutter_cli/actions"><img src="https://img.shields.io/github/actions/workflow/status/igorsmoleac/rekeens_flutter_cli/e2e_smoke.yml?branch=main" alt="E2E Smoke"></a>
  <a href="https://codecov.io/gh/igorsmoleac/rekeens_flutter_cli"><img src="https://codecov.io/gh/igorsmoleac/rekeens_flutter_cli/graph/badge.svg?branch=main" alt="Codecov"></a>
  <a href="https://opensource.org/licenses/MIT"><img src="https://img.shields.io/badge/license-MIT-green.svg" alt="License"></a>
</p>

---

<p align="center">
  <p align="center">
  <img src="https://raw.githubusercontent.com/igorsmoleac/rekeens_flutter_cli/main/assets/demo.gif" alt="Rekeens Flutter CLI Demo" width="800" />
</p>

---

## Highlights

- **Deterministic Scaffolding** &mdash; Creates a runnable Flutter app with routing, theme tokens, error models, and networking pre-wired.
- **Feature-First Architecture** &mdash; Enforces domain boundaries (`data`, `domain`, `presentation`) per business feature.
- **Typed Code Generators** &mdash; Scaffolds features, screens, repositories, services, datasources, use cases, providers, and typed models with serialization.
- **State Management Adaptability** &mdash; Auto-detects Riverpod (`StateNotifier`) or BLoC (`Cubit`) in the target project.
- **Presets and Configs** &mdash; Predefined profiles (`minimal`, `mobile`, `full`) and team-wide defaults via `rekeens.yaml`.
- **Lifecycle Hooks** &mdash; Executes arbitrary shell commands (format, analyze, code generation) around project creation and component generation.
- **Environment Diagnostics** &mdash; Built-in `doctor` command to inspect your local Flutter and Dart toolchain.

For complete specifications and template override guides, see the [Technical Documentation](DOCUMENTATION.md).

---

## Installation

Activate globally via Dart:

```bash
dart pub global activate rekeens_flutter_cli
```

Verify the installation and check system prerequisites:

```bash
rekeens doctor
```

*(Ensure your global pub cache bin directory is in your system `PATH`)*

---

## Quick Start

### 1. Create a Project

```bash
# Interactive wizard
rekeens create my_app

# Or use a preset
rekeens create my_app --preset=mobile

# Or use CLI flags
rekeens create my_app --state-management=riverpod --router=go_router --networking=dio --localization
```

#### Presets

| Preset | Platforms | State | Router | Network | Storage | Localization | Codegen |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **`minimal`** | `android, ios` | None | None | None | None | No | No |
| **`mobile`** | `android, ios` | Riverpod | GoRouter | Dio | SharedPreferences | Yes | No |
| **`full`** | `android, ios, windows, linux, macos, web` | Riverpod | GoRouter | Dio | SecureStorage | Yes | Yes (`freezed`, `json_serializable`) |

---

### 2. Generate Components

Inside your project directory, scaffold modular code using `rekeens generate` (or `rekeens g`):

```bash
# Generate a complete feature structure
rekeens g feature auth

# Generate a typed model with JSON serialization
rekeens g model auth user id:string name:string email:string? age:int createdAt:datetime \
  address:AddressModel? orders:List<OrderModel> role:enum Role metadata:Map<String, dynamic>

# Update an existing model: add or remove fields without manual editing
rekeens g model auth user --add-field phone:string? --add-field age:int
rekeens g model auth user --remove-field age

# Generate screen, repository, service, and state provider
rekeens g screen auth login
rekeens g repository auth user
rekeens g service auth api
rekeens g provider auth session

# Generate domain-layer entities and use cases
rekeens g entity auth user
rekeens g usecase auth login

# Generate a data source (interface + HTTP implementation)
rekeens g datasource auth user_api
```

*The provider generator automatically detects whether your project uses **Riverpod** (generates `StateNotifierProvider` + `StateNotifier` + state class) or **BLoC** (generates Cubit + State).*

---

## Architecture

Generated projects follow a modular **Feature-First Clean Architecture**:

```text
lib/
├── app/                  # Application bootstrap, routing and theme
├── core/                 # Shared network client, storage, error models, utils
├── features/             # Business modules
│   └── <feature_name>/
│       ├── data/         # Models (with JSON mapping), datasources, repositories
│       ├── domain/       # Entities, repository interfaces, use cases
│       └── presentation/ # UI pages, state providers (Riverpod/Bloc), widgets
├── shared/               # Reusable presentation widgets and design tokens
├── l10n/                 # Localization catalogs (.arb files)
└── main.dart             # Application entrypoint
```

> **Note:** Currently, only `feature-first` architecture is supported. Additional architecture patterns are planned for future releases.

---

## Command Reference

| Command | Description | Example |
| :--- | :--- | :--- |
| `rekeens doctor` | Inspects local development toolchain | `rekeens doctor` |
| `rekeens create <name>` | Scaffolds a new Flutter application | `rekeens create my_app --preset=mobile` |
| `rekeens list` | Lists all available presets and generators | `rekeens list` |
| `rekeens g feature <name>` | Scaffolds feature layers (`data`, `domain`, `presentation`) | `rekeens g feature profile` |
| `rekeens g screen <feature> <name>` | Creates a screen widget inside a feature | `rekeens g screen profile settings` |
| `rekeens g model <feature> <name> [fields]` | Creates a typed model with `fromJson`/`toJson`; supports primitives, `DateTime`, `List<>`, custom models, enums, `Map` | `rekeens g model profile user name:string age:int role:enum Role` |
| `rekeens g model <feature> <name> --add-field / --remove-field` | Updates an existing model: adds `name:type` fields and/or removes fields by name, then regenerates the file | `rekeens g model profile user --add-field phone:string? --remove-field age` |
| `rekeens g repository <feature> <name>` | Creates a repository (interface + implementation) inside a feature | `rekeens g repository profile user` |
| `rekeens g service <feature> <name>` | Creates an API service inside a feature | `rekeens g service profile user_api` |
| `rekeens g provider <feature> <name>` | Creates a Riverpod `StateNotifierProvider` or BLoC Cubit | `rekeens g provider profile profile_state` |
| `rekeens g entity <feature> <name>` | Creates a domain entity inside a feature | `rekeens g entity profile user` |
| `rekeens g usecase <feature> <name>` | Creates a domain use case inside a feature | `rekeens g usecase profile update_profile` |
| `rekeens g datasource <feature> <name>` | Creates a data source (interface + HTTP impl) inside a feature | `rekeens g datasource auth user_api` |
| `rekeens config init` | Generates a `rekeens.yaml` default configuration file | `rekeens config init` |

*Pass `-f, --force` to overwrite existing files, or `-n, --dry-run` to preview actions without writing to disk.*

---

## Configuration (`rekeens.yaml`)

Define shared team defaults and lifecycle hooks in `rekeens.yaml`:

```yaml
defaults:
  platforms: [android, ios, windows]
  architecture: feature-first
  state_management: riverpod
  router: go_router
  networking: dio
  storage: shared_preferences
  localization: true
  theme: material3
  codegen: false

hooks:
  before_create:
    - echo "Starting project creation"
  after_create:
    - echo "Project created"
  after_generate:
    - run: dart format lib/
      description: Auto-format generated Dart files
```

---

## Documentation

For full guides on:
- Architecture layer responsibilities and data flow
- Advanced CLI flags and CI/CD integration
- Model generator field types and nullability rules
- Overriding templates via `~/.rekeens/templates/` or `./.rekeens/templates/`
- Troubleshooting and local development workflows

See the [Technical Documentation (DOCUMENTATION.md)](DOCUMENTATION.md).

Want to contribute? See [CONTRIBUTING.md](CONTRIBUTING.md) for the branch model, commit conventions, and local checks.

A runnable example lives in [`example/`](example/README.md): [`example/main.dart`](example/main.dart) drives all nine generators against a temporary demo project and prints the resulting file tree — run it with `dart run example/main.dart`.

---

## License & Author

Developed by **Igor Smoleac** for **Rekeens**.  
Released under the [MIT License](LICENSE).
