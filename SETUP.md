# Putting Friction online: setup guide

Total time is about 30–45 minutes. Everything here is free.

You'll make three free accounts:
- **GitHub** stores the code.
- **Supabase** is the database and handles sign-ins.
- **Cloudflare** hosts the website.

Keep these private and never paste them anywhere public:
- your Supabase **database password**
- the Supabase **secret / service_role key**
- your **admin password**

---

## Step 1: Put the code on GitHub (about 5 min)

1. Go to github.com and sign up, or sign in if you already have an account.
2. Click **+** (top right), then **New repository**.
3. Set the name to `friction`. It can be Public or Private. Click **Create repository**.
4. On the new page, click **uploading an existing file**.
5. Unzip `friction-online.zip` on your computer. Open the folder and drag **everything inside it** into the GitHub page: `index.html`, `admin.html`, `config.js`, `privacy.html`, `terms.html`, `SETUP.md` and the `edition` and `supabase` folders. Drag the files themselves, not the outer folder.
6. Click **Commit changes**.

## Step 2: Set up the database on Supabase (about 15 min)

1. Go to supabase.com, click **Start your project** and sign up. The easiest way is **Continue with GitHub**.
2. Click **New project** and fill it in:
   - **Name:** `friction`.
   - **Database password:** click **Generate**, then save it in your password manager. You won't need it often.
   - **Region:** the one closest to most of your users. For the US, pick East US.
3. Click **Create**, then wait 1–2 minutes while it sets up.
4. **Create the tables.** In the left menu, open **SQL Editor**, then **New query**. Open `supabase/setup.sql` from the zip, copy all of it, paste it in, and click **Run**. You should see "Success. No rows returned."
5. **Turn on no-email accounts.** In the left menu, go to **Authentication**, then **Sign In / Providers**. Turn on **Allow anonymous sign-ins** and click **Save**. This lets people post and vote without giving an email.
6. **Copy your two connection values.** Go to **Project Settings** (the gear icon), then **API Keys**. Copy:
   - the **Project URL**, which looks like `https://abcdefgh.supabase.co`. If it isn't on that page, look under **Data API**.
   - the **publishable key**, which starts with `sb_publishable_`. If you only see older keys, use the one labelled **anon / public**.

   Don't copy the **secret** or **service_role** key.
7. **Paste them into the site.** On GitHub, open your `friction` repository and click `config.js`. Click the pencil icon, replace the two `YOUR-…` values (keep the quotes), and click **Commit changes**.

## Step 3: Make your admin login (about 3 min)

1. In Supabase, go to **Authentication**, then **Users**. Click **Add user**, then **Create new user**.
2. Enter your email and a strong password, and tick **Auto Confirm User**. Click **Create user**.
3. Go to **SQL Editor**, then **New query**. Paste the lines below, put your email in place of the example, and click **Run**:

   ```sql
   insert into public.admins (user_id)
   select id from auth.users where email = 'your-email@example.com';
   ```

## Step 4: Put the site online with Cloudflare (about 10 min)

1. Go to dash.cloudflare.com and sign up.
2. In the left menu, open **Workers & Pages**. Click **Create**, choose the **Pages** tab, then **Connect to Git**.
3. Connect your GitHub account and choose the `friction` repository. Click **Begin setup**.
4. Fill in the build settings:
   - **Framework preset:** None
   - **Build command:** leave it empty. If it insists on something, type `exit 0`.
   - **Build output directory:** leave it empty. If it insists on something, type `/`.
5. Click **Save and Deploy**. After about a minute you'll get an address like `https://friction-abc.pages.dev`.
6. Back in Supabase, go to **Authentication**, then **URL Configuration**. Set **Site URL** to that address and click **Save**.

From now on, any change saved to GitHub updates the live site by itself within a minute or two.

## Step 5: Test it

1. Open your `pages.dev` address. You should see today's Edition.
2. Go to **Feed** and post a test problem. It will ask you for a display name. Say "me too", open the problem and add a workaround.
3. Open the same address with `/admin.html` on the end, for example `https://friction-abc.pages.dev/admin.html`. Sign in with your admin email and password. You should see your visit and your test post. Delete the test post from **Newest posts**.
4. Try the site on your phone too.

## Step 6: Before you share it

1. Edit `privacy.html` and `terms.html` on GitHub and replace `[YOUR CONTACT EMAIL]` with an email you check. If you're under 18, ask a parent or guardian to look over these pages with you, since you'd be running a public site.
2. Share it with a few friends first. Check the admin page every day or two for reports.
3. Connect your `friction` GitHub repository to Claude and say so in the chat. Claude will then change the 7am daily update to save each new edition into the repository, and the live site will update itself.

## Optional, later

- **Your own domain** (about $10–15 a year, for example `getfriction.com`). Buy it through Cloudflare (**Domain Registration**), then in your Pages project go to **Custom domains** and add it.
- **Email sign-in**, so people can keep their account across devices. Supabase's built-in email only reaches your own team, so you'd first connect an email-sending service (for example Resend or Brevo) under **Authentication**, then **Emails**, then **SMTP Settings**.
- **Bot protection.** If spam shows up, add Cloudflare Turnstile under **Authentication**, then **Attack Protection**. Claude can add the matching code to the site.

## If something goes wrong

- **Yellow "read-only preview" banner:** `config.js` still has the `YOUR-…` values, or one of the two values is pasted wrong.
- **"Couldn't start your account":** anonymous sign-ins are off (step 2.5).
- **Admin page says you're not an admin:** run step 3.3 again with exactly the email you created.
- **Site didn't update after an edit:** in Cloudflare, open the project, then **Deployments**, and check the newest one finished.
