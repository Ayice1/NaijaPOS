const SUPABASE_URL = "https://dnettwavammjoshvwydo.supabase.co/rest/v1/";
const SUPABASE_PUBLISHABLE_KEY = "sb_publishable_1Kiw3XOplUR6pX56dfP1Ow_r-GUzOJK";

const supabaseClient = window.supabase.createClient(
  SUPABASE_URL,
  SUPABASE_PUBLISHABLE_KEY
);
