
// NaijaPOS authentication and staff identity

async function registerUser(email, password) {
  const { data, error } = await supabaseClient.auth.signUp({
    email,
    password
  });

  if (error) throw error;
  return data;
}

async function loginUser(email, password) {
  const { data, error } = await supabaseClient.auth.signInWithPassword({
    email,
    password
  });

  if (error) throw error;
  return data;
}

async function logoutUser() {
  const { error } = await supabaseClient.auth.signOut();
  if (error) throw error;
  window.location.href = "login.html";
}

async function getCurrentUser() {
  const { data, error } = await supabaseClient.auth.getUser();
  if (error) throw error;
  return data.user;
}

async function getBusinessContext() {
  const user = await getCurrentUser();

  if (!user) return null;

  const { data: membership, error: memberError } =
    await supabaseClient
      .from("business_members")
      .select("business_id, role")
      .eq("user_id", user.id)
      .limit(1)
      .maybeSingle();

  if (memberError) throw memberError;
  if (!membership) return null;

  const { data: business, error: businessError } =
    await supabaseClient
      .from("businesses")
      .select("id, name")
      .eq("id", membership.business_id)
      .single();

  if (businessError) throw businessError;

  const { data: profile, error: profileError } =
    await supabaseClient
      .from("staff_profiles")
      .select("full_name")
      .eq("business_id", membership.business_id)
      .eq("user_id", user.id)
      .maybeSingle();

  if (profileError) throw profileError;

  return {
    user,
    business,
    role: membership.role,
    fullName: profile?.full_name || user.email
  };
}

async function requireLogin() {
  const user = await getCurrentUser();

  if (!user) {
    window.location.href = "login.html";
    return null;
  }

  return user;
}
async function createStaff(email, fullName, role) {
  const context = await getBusinessContext();

  if (!context) {
    throw new Error("Business account not found.");
  }

  const { data, error } = await supabaseClient.functions.invoke(
    "create-staff",
    {
      body: {
        business_id: context.business.id,
        email: email,
        full_name: fullName,
        role: role
      }
    }
  );

  if (error) throw error;
  if (data?.error) throw new Error(data.error);

  return data;
}
