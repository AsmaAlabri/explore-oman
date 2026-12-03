AUTOMATED TEST FILES - INSTALLATION

Copy:
  lib/profile_validators.dart -> your project's lib/profile_validators.dart
  test/edit_profile_test.dart -> your project's test/edit_profile_test.dart
  test/manage_events_test.dart -> your project's test/manage_events_test.dart

Two small source edits are required:

1) In lib/edit_profile.dart:
   Add this import:
     import 'profile_validators.dart';

   Replace the name TextFormField validator with:
     validator: validateProfileName,

   Replace the email TextFormField validator with:
     validator: validateProfileEmail,

   The helper functions preserve the same translation keys used by
   the validators already in your screen.

2) In lib/events.dart:
   Replace:
     final eventsRef = FirebaseDatabase.instance.ref('events');

   With:
     DatabaseReference get eventsRef =>
         FirebaseDatabase.instance.ref('events');

   This makes the Firebase reference lazy. Importing EventItem in a unit
   test will no longer initialize/access Firebase unless eventsRef is used.
   Runtime behaviour in the app remains the same.

Then run from the project directory:
  flutter test test/edit_profile_test.dart
  flutter test test/manage_events_test.dart
  flutter test

SCOPE:
- Edit Profile tests cover the actual extracted name/email validators.
- Manage Events tests cover EventItem data mapping and Arabic fallback.
- These are unit tests. They do NOT yet exercise Firebase save/update/delete
  operations or the full screen navigation. Those require a fake/injected
  Firebase database and are not claimed as covered here.
