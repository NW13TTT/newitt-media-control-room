# Essex Paranormal Control Room review build

This build compiles from the customer development branch. It is for local QA.
It has no Supabase connection values baked in. Authentication and customer
operations require a separately configured build against an isolated test
project. Keep example events and reservations out of the live customer account.

## Run locally

With the official Flutter 3.47.2 SDK on the PATH, run these checks from the repository root.

```sh
flutter pub get --enforce-lockfile
flutter analyze --no-pub
flutter test --no-pub
flutter build web --release --no-pub
python3 -m http.server 8080 --bind 127.0.0.1 --directory build/web
```

Open http://127.0.0.1:8080. For a compiled download, run the same Python command
from the extracted folder with `--directory web`.

For a fixture backend, `bash tool/prepare_local_supabase.sh` prepares a local
Supabase project directory without changing any remote project. The Supabase
CLI and container runtime are required to start it. The isolated database also
needs the booking schema and staff RPCs that the application uses. Compile with
a private build-config file containing the isolated project's
`SUPABASE_URL` and `SUPABASE_PUBLISHABLE_KEY`. Use
`--dart-define-from-file=/path/to/isolated-build-config.json`; never provide a
service-role or secret key to Flutter.

## Customer checks

- Under **My Website**, open **Manage Essex Paranormal events**. Create an
  overnight event, attach one JPEG, PNG or WebP, preview, and save the draft.
  Check that another tenant cannot open its private artwork URL.
- Publish a fixture event. Confirm the publication state and check the public
  fixture site. Unpublish it and check that the booking records still exist.
  Private staged artwork needs a separate publication step before it can appear
  publicly. Editing a published listing still requires unpublishing it first.
- Open the **Essex Paranormal booking calendar** and expand a published fixture
  event. Set capacity, then add a manual booking with a lead guest and place
  count. Verify that the booking appears as confirmed and unpaid and that
  the optional email can be blank. Manual bookings do not take payments.
- The fixtures must cover owner access, a second tenant, duplicate
  reservations and concurrent requests at the capacity limit before release.

## Wix access

Obtain authorised access to Lewis’s Wix site and stable Wix service or event
identifiers with their public booking URLs. Confirm which Wix product owns each
event. For Wix Bookings, start with the least-privileged booking-read scope.
Validate signatures on webhook deliveries, bind the Wix site to the correct
tenant and deduplicate deliveries by Wix event ID. Reconcile test records in an
isolated project before enabling synchronisation. Keep event checkout closed
until capacity, destinations and payment arrangements have been verified.
