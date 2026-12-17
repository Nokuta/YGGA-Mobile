# YGGA Mobile (Flutter, Android)

Android equivalent of the PHP/MySQL YGGA

## Run

    flutter create --platforms=android --org id.ygga --project-name ygga_mobile .
    rm -f test/widget_test.dart
    flutter pub get
    flutter run

Run `flutter create` inside this folder so it only adds the `android/` scaffolding and keeps `lib/` and `pubspec.yaml`.
If it overwrites `pubspec.yaml`, restore the dependency list from the version shipped here.

## Demo accounts

| Role     | Email               | Password      |
|----------|---------------------|---------------|
| owner    | owner@ygga.test     | Owner123!     |
| staff    | staff@ygga.test     | Staff123!     |
| customer | customer@ygga.test  | Customer123!  |

dewi@ygga.test (customer) has the same password, and rizky@ygga.test is a deactivated account.

## Architecture

Standalone app: the data lives in a local SQLite database on the phone (same six tables as db_ygga.sql from https://github.com/Nokuta/YGGA). All business
rules are in `lib/data/repository.dart`.
