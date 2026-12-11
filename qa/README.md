# Class Q&A (QR code questions for big classes)

A free, Mentimeter-style Q&A for lectures. Students scan a QR code on the
projector, type questions on their phones (anonymous by default), and upvote
each other's questions. The lecturer screen shows the questions live, sorted by
votes. There is also a simple **word cloud** mode.

- No app and no login for students. It works in any phone browser.
- Tested with 150 simulated students at once, with no errors.
- Free: the pages are hosted on GitHub Pages, and the questions are stored in a
  free Supabase database.

---

## One-time setup (about 10 minutes)

You only do this once. After that, every class is just "open the page, press
Start session".

### Step 0. Turn on the website (GitHub Pages)

1. Open <https://github.com/sharifahmanaf91-gif/teaching/settings/pages>.
2. Under **Build and deployment > Source**, choose **Deploy from a branch**.
3. Under **Branch**, choose `claude/project-thread-ic6qxs` and `/ (root)`,
   then press **Save**. After 1 to 2 minutes the Q&A is online at
   <https://sharifahmanaf91-gif.github.io/teaching/qa/>.

### Step 1. Create the free database (Supabase)

1. Go to <https://supabase.com> and press **Start your project**. Sign in with
   your GitHub account (or email).
2. Press **New project**. Give it any name (for example `class-qa`), type any
   database password (you will not need it again), choose the region
   **Southeast Asia (Singapore)**, and press **Create new project**. Leave
   "Enable Data API" ticked. Wait about 1 minute.
3. In the left menu, open **SQL Editor**, press **New query**, paste everything
   from the file [`setup.sql`](setup.sql), and press **Run**. It should say
   "Success. No rows returned".
4. Press the **Connect** button at the top (or go to **Project Settings > API
   Keys**) and copy two things:
   - the **Project URL** (looks like `https://abcdefghijkl.supabase.co`)
   - the **publishable** key (starts with `sb_publishable_`) or, on older
     projects, the **anon public** key (a long text starting with `eyJ`).

### Step 2. Put the two values into `config.js`

Open [`config.js`](config.js) on GitHub, press the pencil icon (Edit), paste the
two values between the quotes, and press **Commit changes**.

```js
window.QA_CONFIG = {
  SUPABASE_URL: "https://abcdefghijkl.supabase.co",
  SUPABASE_KEY: "sb_publishable_xxxxxxxxxxxx"
};
```

These two values are safe to publish: the database only allows the actions the
Q&A needs (send a question, vote, and lecturer actions that need the secret
lecturer link).

---

## Using it in class

1. On the lecturer computer, open
   **https://sharifahmanaf91-gif.github.io/teaching/qa/**
2. Type a title (for example *Paediatric Nursing: Fever in children*) and
   press **Start session**.
3. The lecturer screen opens with a big QR code and a 5-letter code. Show it
   on the projector and press **Full screen**.
4. Students scan the QR code with their phone camera (or open the link and type
   the code) and send questions.
5. On your screen:
   - **Most votes / Newest** changes the order.
   - **Show big** puts one question full-screen for discussion.
   - **📌 Discuss now** puts a question at the top of every phone.
   - **✓ Answered** greys it out and moves it down.
   - **Hide** removes rude or off-topic questions from everyone's screen.
   - **Hide QR** gives the questions the whole screen.
6. **Word cloud:** press **Word cloud**, type your question (for example
   *One word: how does a febrile child look?*), and press **Start new word
   cloud**. Each student can send up to 3 words; repeated words grow bigger.
   Press **Start new word cloud** again for the next question.
7. **Paused** stops new questions (for example during a quiz).
8. After class, open **More options > Download questions** to save the
   questions as a CSV file that opens in Excel.

Your sessions are remembered on that computer. To open the same session on
another device (for example your phone), use **More options > Copy lecturer
link**. Keep that link private, because anyone with it can hide questions.

---

## Good to know

- **Free limits.** The free Supabase plan is plenty for several classes a day
  (it does not limit the number of requests, and each phone only downloads the
  questions that changed). The free database holds millions of short questions,
  so it will not fill up. Running `setup.sql` again wipes all old sessions and
  starts fresh.
- **Paused projects.** Supabase pauses a free project after 7 days with no use.
  If the Q&A says "No connection" after a long break, log in to Supabase and
  press **Restore project** (takes about 2 minutes). Opening the Q&A at least
  once a week avoids this.
- **Anonymity.** Students' names are never collected unless they tick "Show my
  name". Each phone gets a random id so it can only vote once per question and
  cannot flood the session (maximum 5 posts per minute).
- **Campus Wi-Fi.** Works fine when 100+ students share the same Wi-Fi, because
  limits are per phone, not per network.

## Files

| File | What it is |
| --- | --- |
| `index.html` | Start page and the student page (the QR code opens this) |
| `present.html` | Lecturer screen with QR code, questions and word cloud |
| `common.js`, `style.css` | Shared code and design |
| `config.js` | Your Supabase address and key |
| `setup.sql` | Creates the database tables (run once in Supabase) |
| `vendor/qrcode.js` | QR code generator (MIT licence, Kazuhiko Arase) |
