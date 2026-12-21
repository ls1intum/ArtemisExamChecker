# Artemis Exam Checker

The Artemis Exam Participation Checker iPad application (in short: `Exam Checker`) is designed to streamline the process of checking student attendance during onsite exams conducted with the Artemis platform.
The application replaces the traditional paper-based method with a digitalized process, making tracking and managing student attendance easier.
The application includes features such as student identification, digital signing, and attendance tracking.
The Artemis web platform was adapted to support additional exam management tasks, such as uploading the seating arrangement and images for students.

## Architecture

The `Exam Checker` primarily comprises two screens: the *Exam Overview* and the *Student Detail View*.
Each view utilizes the *Design Library* for shared UI components and employs the *Common Utility* for additional utility functionalities such as date formatting.

Each UI-related subsystem is associated with a dedicated service.
These services use the shared *API Client* for network communication with the server.
Additional components are employed for user handling, including the *Login* subsystem for handling the authentication process and the *Account* subsystem for account management functionalities.

For the sake of simplicity, the referenced figure (`exam-checker-subsystem`) does not show all `Core Module` subsystems.
Therefore the *User Session Store*, *Artemis Profile Info*, and *Shared Models* subsystems are not shown in the figure.
However, `Exam Checker` also uses these subsystems.
More information about the `Core Module` can be found [here](https://github.com/ls1intum/artemis-ios-core-modules/blob/main/README.md).

![Subsystem decomposition of the Exam Checker application](docs/EXAM-CHECKER-subsystem.png)

*Figure: Subsystem decomposition of the `Exam Checker` application.*

## Development

The project needs Xcode 27.3 or later with Swift 6.4.3 and the iOS 26 SDK. The code lives in the Swift package `ArtemisExamCheckKit`, and the app target `ArtemisExamCheck` only hosts it. The project uses the new Xcode project format (`project.xcproj`), and the package enables the language features that Swift 7 turns on by default.

```sh
scripts/test.sh          # builds and tests on a new iPad simulator, fails on a test failure or a build warning
scripts/test.sh --clean  # the same from scratch
scripts/lint.sh          # SwiftLint in the version that Package.resolved pins
```

`scripts/test.sh` keeps its build products between runs, so a run after a small change takes a fraction of the first one.

### End-to-end tests

The UI tests in `ArtemisExamCheckE2ETests` (scheme `ArtemisExamCheckE2E`) run the app against a real Artemis server. They log in with a custom instance, load the exam list, open the test exam, and check in one student with correct details and one with an incorrect name, each with a signature. Afterwards they start the app again and reopen the exam, which loads the check-ins from the server.

```sh
scripts/e2e-test.sh      # E2E_KEEP_SERVER=1 keeps the server running afterwards
```

The script first builds the tests (`scripts/test.sh --build-only build/e2e-products`), and only then starts the server. The build and the test run can also happen on different Macs with the same version of Xcode: copy the folder, keeping its symbolic links (for example as a tar), and run `scripts/e2e-test.sh --products build/e2e-products`, which skips the build.

The script runs Artemis without Docker. `e2e/download-artemis.py` takes the jar out of the latest develop image of Artemis, and the script starts it with JDK 25 and an empty PostgreSQL database (Homebrew's `postgresql@18`; the admin is `artemis_admin`). `e2e/setup-test-data.py` then creates the test data:

- an instructor, who logs in to the app
- three students
- a course and a real exam with the students registered
- the room in `e2e/exam-rooms`, to which Artemis distributes the students

The tests then run on a new simulator, and the script stops the server and removes its data at the end. Each run starts from scratch, because a check-in changes the server.

### Localization

All texts that users see live in the String Catalog `ArtemisExamCheckKit/Sources/ArtemisExamCheckKit/Resources/Localizable.xcstrings`. The app is English only for now.
Every text has a camelCase key (for example `alreadyCheckedIn`), and the code never uses a text literal. Xcode generates a symbol per key, which the code uses directly, the same way as the `artemis-ios-core-modules` do:

```swift
Text(.alreadyCheckedIn)                                    // in a view
String(localized: .examTitleWithCourse(examTitle, course)) // where a String is needed, with the values of %@ and %lld
```

To add a text, add a key to the catalog (`extractionState` `manual`, state `translated`) and use its symbol. Texts with a placeholder use `%@` for strings and `%lld` for integers and get a function with these arguments. `StringCatalogTests` checks that the catalog is found in the package bundle at runtime.

## Continuous integration

GitHub Actions run on the self-hosted Mac agent, except the end-to-end tests, and need no Ruby or fastlane:

- Every push and pull request runs the tests, SwiftLint, the warnings check, an archive with the App Store export and Apple's validation of the IPA (`build-and-test-ios-app.yml`).
- Every day at 03:00 UTC, and on demand, the end-to-end tests run against the latest develop version of Artemis (`e2e-tests.yml`). The self-hosted agent builds them, and a GitHub-hosted Mac (`xcode-27`) with the same Xcode runs them with the prebuilt app, so the server never shares the agent. The workflow installs PostgreSQL there with Homebrew.
- Every push to `develop` then uploads the IPA to TestFlight (`release-ios-app.yml`, `scripts/upload-testflight.sh`).
- The build number is the date and time of the build. Signing is automatic with the App Store Connect API key in the secrets `IOS_APP_STORE_CONNECT_API_KEY_KEY_ID`, `IOS_APP_STORE_CONNECT_API_KEY_ISSUER_ID` and `IOS_APP_STORE_CONNECT_API_KEY_PASSWORD` (the base64 encoded `.p8` file on one line).
- Pull requests from forks are not built on the agent. Someone with write access pushes them to a branch of this repository first.
