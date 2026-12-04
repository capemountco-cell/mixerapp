# Mixer backend

Lives in the existing Supabase project **fillsign** (`qxicmbqqyedtggaowvrr`). Every object is prefixed `mixer_`
so it never touches the other apps sharing that project. These files are a reference copy of what is deployed.
They are not Lovable migrations (they deliberately live outside `supabase/migrations`).

## Pieces

| Piece | What it does |
| --- | --- |
| `sql/mixer.sql` | Tables (`mixer_teams`, `mixer_members`, `mixer_recipes`, `mixer_changes`, `mixer_garnish_photos`, `mixer_ai_usage`, `mixer_ai_global`), RLS on with no client policies, and `security definer` RPCs the app calls with the anon key plus a per-device member token (only its SHA-256 is stored). |
| `functions/mixer-ai` | Shake review: OpenAI vision (`gpt-4.1-mini` by default, override with `MIXER_OPENAI_MODEL`) on 8 frames plus on-device pose metrics. Checks the member token and caps each member at 40 calls a day. JWT verification on. |
| `functions/mixer-llm` | OpenAI-compatible "custom LLM" endpoint used as the brain of the ElevenLabs voice agent **Mixer Coach** (`agent_4301m905tf2benyacj78b0f0fp23`). Only accepts Mixer Coach conversations and caps the whole project at 3000 calls a day. |
| Storage bucket `mixer-photos` | Public read. Upload allowed only into a folder named after an existing team id. 3 MB, images only. |

Secrets used (Supabase → Edge Functions → Secrets): `OPENAI_API_KEY` (already set). Optional: `MIXER_OPENAI_MODEL`, and
`MIXER_LLM_SECRET`, which, if set, must also be added as the custom LLM API key on the ElevenLabs agent.

## Voice

The app opens a WebSocket straight to the public ElevenLabs agent (no key on device). It passes the team's house specs,
mode (`tutor`, `referee`, `shake coach`) and context as dynamic variables, and sends Rush Hour events as
`contextual_update` messages. ElevenLabs does speech in and out; the agent's LLM is `mixer-llm` → OpenAI.
The agent allows 5 concurrent conversations, 150 a day, and 10 minutes each.
