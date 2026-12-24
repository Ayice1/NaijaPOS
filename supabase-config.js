
const SUPABASE_URL = "PASTE_YOUR_PROJECT_URL_HERE";
const SUPABASE_PUBLISHABLE_KEY = "PASTE_YOUR_PUBLISHABLE_KEY_HERE";

if (
  !SUPABASE_URL.startsWith("https://") ||
  SUPABASE_PUBLISHABLE_KEY.startsWith("PASTE_")
) {
  console.warn("NaijaPOS Supabase settings are not configured yet.");
} else {
  window.naijaSupabase = window.supabase.createClient(
    SUPABASE_URL,
    SUPABASE_PUBLISHABLE_KEY
  );
}
