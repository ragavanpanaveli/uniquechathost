-- ==========================================
-- 1. CLEANUP (Removing everything for a fresh start)
-- ==========================================
DROP TABLE IF EXISTS public.messages CASCADE;
DROP TABLE IF EXISTS public.chat_group_members CASCADE;
DROP TABLE IF EXISTS public.chat_groups CASCADE;
DROP TABLE IF EXISTS public.friend_requests CASCADE;
DROP TABLE IF EXISTS public.friends CASCADE;
-- NOTE: We are NOT dropping 'profiles' to keep your existing users.

-- ==========================================
-- 2. TABLES
-- ==========================================

-- Friends Table
CREATE TABLE public.friends (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  user_id UUID REFERENCES public.profiles(id) ON DELETE CASCADE,
  friend_id UUID REFERENCES public.profiles(id) ON DELETE CASCADE,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
  UNIQUE(user_id, friend_id)
);

-- Friend Requests Table
CREATE TABLE public.friend_requests (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  sender_id UUID REFERENCES public.profiles(id) ON DELETE CASCADE,
  receiver_id UUID REFERENCES public.profiles(id) ON DELETE CASCADE,
  status TEXT DEFAULT 'pending', -- pending, accepted, rejected
  created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
  UNIQUE(sender_id, receiver_id)
);

-- Chat Groups Table
CREATE TABLE public.chat_groups (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  name TEXT NOT NULL,
  description TEXT, -- This was missing!
  avatar_url TEXT,
  created_by UUID REFERENCES public.profiles(id) ON DELETE CASCADE,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- Chat Group Members Table
CREATE TABLE public.chat_group_members (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  group_id UUID REFERENCES public.chat_groups(id) ON DELETE CASCADE,
  user_id UUID REFERENCES public.profiles(id) ON DELETE CASCADE,
  status TEXT DEFAULT 'pending', -- pending, accepted
  role TEXT DEFAULT 'member',    -- member, admin
  joined_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
  UNIQUE(group_id, user_id)
);

-- Messages Table
CREATE TABLE public.messages (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  sender_id UUID REFERENCES public.profiles(id) ON DELETE CASCADE,
  receiver_id UUID REFERENCES public.profiles(id) ON DELETE CASCADE, -- NULL for groups
  group_id UUID REFERENCES public.chat_groups(id) ON DELETE CASCADE, -- NULL for 1-on-1
  content TEXT NOT NULL,
  is_seen BOOLEAN DEFAULT FALSE,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- ==========================================
-- 3. RLS & PERMISSIONS
-- ==========================================

ALTER TABLE public.friends ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.friend_requests ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.chat_groups ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.chat_group_members ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.messages ENABLE ROW LEVEL SECURITY;

GRANT ALL ON ALL TABLES IN SCHEMA public TO authenticated;
GRANT ALL ON ALL TABLES IN SCHEMA public TO service_role;
GRANT ALL ON ALL SEQUENCES IN SCHEMA public TO authenticated;
GRANT ALL ON ALL SEQUENCES IN SCHEMA public TO service_role;

-- ==========================================
-- 4. POLICIES (No Recursion Fix)
-- ==========================================

-- Groups: Visible if creator OR if you are in memberships table
CREATE POLICY "groups_select_policy" ON public.chat_groups FOR SELECT 
USING (
  created_by = auth.uid() OR 
  id IN (SELECT group_id FROM public.chat_group_members WHERE user_id = auth.uid())
);
CREATE POLICY "groups_insert_policy" ON public.chat_groups FOR INSERT WITH CHECK (auth.uid() = created_by);

-- Memberships: Visible to everyone authenticated (to find group members)
CREATE POLICY "members_select_policy" ON public.chat_group_members FOR SELECT USING (auth.role() = 'authenticated');
CREATE POLICY "members_insert_policy" ON public.chat_group_members FOR INSERT WITH CHECK (true);
CREATE POLICY "members_update_policy" ON public.chat_group_members FOR UPDATE USING (user_id = auth.uid());

-- Messages
CREATE POLICY "messages_select_policy" ON public.messages FOR SELECT 
USING (
  sender_id = auth.uid() OR 
  receiver_id = auth.uid() OR 
  group_id IN (SELECT group_id FROM public.chat_group_members WHERE user_id = auth.uid() AND status = 'accepted')
);
CREATE POLICY "messages_insert_policy" ON public.messages FOR INSERT WITH CHECK (auth.uid() = sender_id);

-- Friends & Requests
CREATE POLICY "friends_all" ON public.friends FOR ALL USING (auth.uid() = user_id OR auth.uid() = friend_id);
CREATE POLICY "requests_all" ON public.friend_requests FOR ALL USING (auth.uid() = sender_id OR auth.uid() = receiver_id);

-- Group Membership Update
CREATE POLICY "members_update" ON public.chat_group_members FOR UPDATE USING (user_id = auth.uid());

-- Profiles (If not already set)
DROP POLICY IF EXISTS "Public profiles are viewable by everyone" ON public.profiles;
CREATE POLICY "Public profiles are viewable by everyone" ON public.profiles FOR SELECT USING (true);
