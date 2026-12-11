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

Local foundation milestone (verified on disposable local stack `looply-mig0001-test` only; read-only inspection, `transaction_read_only = on`; not remote/staging/production): migrations `20261210000000_looply_foundation`, `20261210000100_public_schema_usage_correction`, and `20261211000000_looply_identity_tables` are recorded in `supabase_migrations.schema_migrations` as applied. Verified effective schema permissions: public USAGE/CREATE = anon `false/false`, authenticated `true/false`, service_role `true/false`, postgres `true/true`; private USAGE/CREATE = anon/authenticated/service_role `false/false`, postgres `true/true`. Migration 0002 created the 6 identity tables (`public.profiles`, `public.profile_private`, `public.account_states`, `public.user_preferences`, `public.user_roles`, `public.account_deletion_requests`) with RLS enabled on all six. No application RLS policies, application grants, application RPCs, application triggers, seed data, or runtime application/RLS tests have been implemented or verified. The foundation helper `private.set_updated_at()` exists as part of the foundation scope and is not an application trigger. Migration history and local inspection do not prove remote, staging, or production state. No hosted or production Supabase project has been linked, accessed, or migrated. No production migration is authorized.
