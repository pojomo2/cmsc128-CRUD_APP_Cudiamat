# CMSC 128 — Multi-Account To-Do List (Final)

A desktop To-Do List app with user accounts, personal tasks, and collaborative lists. Built with **C# / .NET 10** and **Avalonia UI**, backed by **SQLite** through **Entity Framework Core**.

This README covers the final state of the project (Lab 4): backend refactor, UX/UI improvements, and how to run or install the app.

## Contents

1. [Tech stack](#tech-stack)
2. [Features](#features)
3. [Merge history (Labs 1–4)](#merge-history-labs-14)
4. [Database schema](#database-schema)
5. [Ownership and access checks (UBAC)](#ownership-and-access-checks-ubac)
6. [Lab 4: what was refactored and why](#lab-4-what-was-refactored-and-why)
7. [UX/UI improvements](#uxui-improvements)
8. [Running locally](#running-locally)
9. [Accessing the deployed app](#accessing-the-deployed-app)
10. [Data operations (equivalent to API endpoints)](#data-operations-equivalent-to-api-endpoints)
11. [Project structure](#project-structure)
12. [Configuration and secrets](#configuration-and-secrets)

## Tech stack

| Layer | Choice | Why |
|---|---|---|
| Language / runtime | C# on .NET 10 | Same stack as Labs 1–3. |
| UI | [Avalonia UI](https://avaloniaui.net/) 12 (MVVM) with `CommunityToolkit.Mvvm` | Cross-platform desktop UI; source generators (`[ObservableProperty]`, `[RelayCommand]`) cut MVVM boilerplate. |
| Database | SQLite via EF Core (`Microsoft.EntityFrameworkCore.Sqlite`) | Single-file, zero-configuration database, which is appropriate for a local desktop app. |
| Schema management | EF Core migrations, applied automatically at startup with `Database.Migrate()` | Reproducible schema; no manual setup for a fresh clone. |
| Password hashing | `BCrypt.Net-Next` | Salted, slow hash. Plaintext passwords are never stored. |
| Password-reset email | `MailKit` (SMTP) | Sends a time-limited reset code. |

## Features

- Registration, login, logout, and persistent sessions (you land back in your own list after a restart).
- Password reset by emailed code (expires in 30 minutes) and a profile view.
- Add / edit / complete / delete tasks with title, due date, priority, and category (Personal, School, Others).
- Delete confirmation dialog and **Undo** after delete.
- **Personal** list plus **collaborative lists**: the owner adds members by email, and members can see and work on that list's tasks. Users never see lists they are not part of.

## Merge history (Labs 1–4)

- **Lab 1 (CRUD To-Do List)** and **Lab 2 (accounts/authentication)** were merged into the Lab 3 application through pull request **#1** (`lab-3-accounts` → `main`). Authentication behavior from Lab 2 (registration, login, BCrypt hashing, session handling) was kept as-is. The Lab 1 task code was changed so every task belongs to a user (`UserId`) and, optionally, to a collaborative list (`ListId`).
- **Lab 4 (refactor + deployment)** was done on `lab-4-refactor` and merged into `main` through pull requests **#2** and **#3**.
- <!-- TODO: add 1–2 sentences about any real merge conflicts you hit and how you resolved them. -->

## Database schema

```
Users (Id PK, Email UNIQUE, DisplayName, PasswordHash, ...)
Sessions (Id PK, UserId FK -> Users)
Lists (Id PK, Name, OwnerId FK -> Users)
ListMemberships (ListId FK -> Lists, UserId FK -> Users)   -- composite PK (ListId, UserId)
Tasks (Id PK, Title, DueDate, Priority, Category, IsDone,
       UserId FK -> Users, ListId FK -> Lists NULLABLE)
```

- Users, tasks, lists, memberships, and sessions are separate tables. User data is referenced by ID and never copied into task rows.
- `Tasks.ListId = NULL` means a **personal** task. A non-null value means the task belongs to a collaborative list, and deleting a list cascades to its tasks.
- `ListMemberships` is the many-to-many join between users and the lists they were added to. Its composite key prevents duplicate memberships.
- `Users.Email` has a unique index.

## Ownership and access checks (UBAC)

All access rules live in one place, `TodoApp/Data/Access.cs`. The view model never builds its own unfiltered query.

| Helper | Rule it enforces |
|---|---|
| `VisibleTo(userId)` | A list is visible only if the user owns it **or** has a membership row for it. |
| `FindVisibleList(listId, userId)` | Returns the list only if it is visible to the user; otherwise `null`. |
| `FindOwnedList(listId, userId)` | Used for owner-only actions such as adding members. |
| `TasksFor(userId, listId)` | `listId == null`: only the user's own personal tasks. Otherwise: tasks of that list, **only if** the user owns or belongs to it. |
| `FindTask(taskId, userId, listId)` | Looks a task up **through** `TasksFor`, so changing a task ID cannot reach someone else's task. |

Because every lookup goes through these helpers, an ID that belongs to another user simply returns `null` and the operation fails safely (the app's equivalent of a 403/404). This is how the app prevents IDOR: a guessed ID is never trusted by itself, it is always combined with the signed-in user's ID in the query.

Security notes:
- Checks are enforced in the data-access layer, not only by hiding UI elements.
- Passwords are hashed with BCrypt, and the session is tied to a user ID.
- Secrets (SMTP credentials) come from environment variables, not from the repo.

## Lab 4: what was refactored and why

| Change | Why |
|---|---|
| **Centralized UBAC** into `Access.cs` (`refactor: centralized UBAC`) | One audited place for ownership/membership checks instead of repeated ad-hoc filters, so a missed check is much harder to introduce. Tests confirm the rules still hold. |
| **Removed duplicate relationships** (migrations `RemoveDuplicateTaskUserRelationship`, `RemoveDuplicateSessionUserRelationship`) | Task↔User and Session↔User were mapped twice. A single FK per relationship keeps the schema normalized and avoids ambiguous EF mappings. |
| **`ListId` made nullable** (`MakeTaskListOptional`) | A personal task is `ListId = NULL` instead of belonging to a hidden "Personal" list row, which removes a redundant row per user. |
| **`AsNoTracking()` on read-only task and list queries** | Display-only queries don't need change tracking, so they use less memory and run faster. |
| **Filtering done in SQL, not in memory** | `TasksFor` / `VisibleTo` build a single `WHERE` query (including the membership check) instead of loading rows and filtering in C#. |
| **Foreign-key indexes** | EF Core creates an index on each FK column by convention (`Tasks.UserId`, `Tasks.ListId`, `ListMemberships.UserId`, ...), which matters because every task query filters by owner or list. |
| **Repo hygiene** | `*.db`, `session.txt`, `bin/`, `obj/` and publish output are git-ignored so no database or build artifacts are committed. |

<!-- TODO: if you changed anything else (e.g. replaced a per-item query loop with a single query), add it here. Only list what you can explain in the defense. -->

## UX/UI improvements

Based on Nielsen's usability heuristics:

- **Recognition over recall:** every control is labeled (*Viewing*, *Due*, *Priority*, *Task Category*) instead of relying on placeholders.
- **Visibility of system status:** the signed-in user's name is always shown, completed tasks are struck through, and list/member actions show a status message.
- **Error prevention and recovery:** delete asks for confirmation and offers **Undo**. Edit mode shows **Save edits** and **Cancel Edit**.
- **Consistency and hierarchy:** one primary button style (blue) for the main action, an outlined red style for destructive actions, and account actions (Profile / Log out) grouped away from task entry.
- **Readability:** higher-contrast text and placeholder colors on the dark theme, and task rows show priority and due date.

## Running locally

**Requirements:** [.NET 10 SDK](https://dotnet.microsoft.com/download). Windows, Linux, and macOS are supported.

```bash
git clone https://github.com/pojomo2/cmsc128-Lab1_CRUD_Cudiamat.git
cd cmsc128-Lab1_CRUD_Cudiamat
dotnet restore
dotnet run --project TodoApp
```

- The database is created and migrated automatically on first launch (`Database.Migrate()`), so no database setup is needed.
- The SQLite file and session file live in the per-user app-data folder (`AppPaths.DatabasePath`): `%LOCALAPPDATA%\TodoApp\todos.db` on Windows, `~/.local/share/TodoApp/todos.db` on Linux.
- Run the tests: `dotnet test`
- Linux rendering issues: `dotnet run --project TodoApp -- --avalonia-render-backend=software`

## Accessing the deployed app

<!-- TODO: keep only the option(s) you actually finish, and make sure the commands below are tested. -->

### Option A: Windows installable/portable build (minimum)

1. Download `TodoApp-win-x64.zip` from [Download TodoApp for Windows](https://github.com/pojomo2/cmsc128-CRUD_APP_Cudiamat/releases/latest/download/TodoApp.zip).
2. Extract it and run `TodoApp.exe`. It is self-contained, so **no .NET install is required**.
3. If Windows SmartScreen warns about an unknown publisher, choose **More info → Run anyway** (the app is unsigned).

To build it yourself:

```bash
dotnet publish TodoApp -c Release -r win-x64 --self-contained true \
  -p:PublishSingleFile=true -p:IncludeNativeLibrariesForSelfExtract=true \
  -o publish/win-x64
```

### Option B: Docker (expanded)

<!-- TODO: fill in once the Dockerfile and docker-compose.yml are added and tested. -->

```bash
docker compose up --build
```

Then open `http://localhost:6080/vnc.html` in a browser.

**Tradeoff:** Avalonia is a native desktop GUI, which can't be served as a normal web page. The container therefore runs the app under a virtual display (Xvfb) and streams it to the browser through noVNC. The instructor needs only Docker Desktop, with no other dependencies. The database is stored in a Docker volume so data persists between restarts.

## Data operations (equivalent to API endpoints)

This is a desktop app with no REST API. The operations below are the equivalent of endpoints, and all of them go through `Access.cs`.

| Operation | Method (in `MainWindowViewModel`) | Ownership check |
|---|---|---|
| Register / login / logout | `AuthViewModel` | Passwords verified with BCrypt; a session is created for the user's ID. |
| List my visible lists | list loading | `db.Lists.VisibleTo(userId)` |
| Create list | `CreateList` | The owner is set to the signed-in user. |
| Add member (by email) | `AddMember` | `FindOwnedList(listId, userId)`: only the owner can add members. |
| Read tasks | `Load` | `TasksFor(userId, listId)` with `AsNoTracking()` |
| Create task | `AddTask` | The task gets `UserId` of the signed-in user; for a shared list, `FindVisibleList` must succeed. |
| Update / toggle task | `SaveEdit`, `ToggleDone` | `FindTask(taskId, userId, listId)`; returns `null` for someone else's task. |
| Delete task | `DeleteTask` | `FindTask(taskId, userId, listId)`. |

<!-- TODO: verify the method names above match MainWindowViewModel.cs before submitting. -->

## Project structure

```
TodoApp/
├── Data/
│   ├── Access.cs              # centralized UBAC / ownership queries
│   ├── AppPaths.cs            # per-user database + session file location
│   └── TodoDbContext.cs       # EF Core context and relationships
├── Migrations/                # EF Core migrations (applied at startup)
├── Models/                    # User, Session, TodoList, TodoItem
├── Services/                  # PasswordHasher (BCrypt), EmailService (MailKit)
├── ViewModels/                # AuthViewModel, MainWindowViewModel
├── Views/                     # MainWindow, AuthView, ProfileView, ConfirmDialog
├── Converters/                # strikethrough / completed-task styling
└── Program.cs, App.axaml(.cs)
TodoApp.Tests/                 # collaboration and access-control tests
```

## Configuration and secrets

Password-reset email needs these environment variables. They are **not** stored in the repo:

| Variable | Purpose |
|---|---|
| `SMTP_USER` | Gmail address used to send reset codes |
| `SMTP_PASSWORD` | Gmail app password |

If they are not set, the app still works, but password-reset emails will fail. No credentials, `.env` files, or database files are committed (see `.gitignore`).