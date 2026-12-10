# LOOPLY

Your world. Your people. Your loop.

LOOPLY is a social networking application designed to help
people express themselves, discover communities and participate
in meaningful daily interactions.

## Product goals
- Android-first, global audience
- Initial audience: adults aged 18+
- Premium dark and light themes
- Real user accounts
- Optional anonymous publishing
- Safe and moderated communities
- Free core experience

## Technology
- React Native
- Expo
- TypeScript
- Supabase
- PostgreSQL
- Git and GitHub

## Development principles
- Security first
- Privacy by design
- Tested functionality
- Version-controlled database migrations
- No fake or unfinished features presented as complete
- No paid services without approval

## Current status
Product specification and environment preparation. Application implementation has not started.

Local foundation milestone (disposable local Supabase test stack only): `supabase/migrations/20261210000000_looply_foundation.sql` exists and was applied to create the `private` schema, `private.set_updated_at()` helper, and foundation schema-privilege/existing-object/default-privilege restrictions. This does not include the unimplemented LOOPLY application database (tables, RLS policies, application-level migrations, triggers/RPCs/grants, seeds, runtime app/RLS tests) or the Android application. No hosted or production Supabase project has been linked, accessed, or migrated. Local foundation verification is not production approval. No production migration is authorized.
