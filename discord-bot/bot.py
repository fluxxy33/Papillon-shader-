"""Papillon Shaders - Discord server setup bot.

/do  : wipes every channel (after a confirmation button), then builds the whole
       Papillon Shaders server: roles, categories, channels, permissions, forums,
       rules with an "I accept" button that gives the Member role.

Run:   put your token in TOKEN below, then: python bot.py
Check: python bot.py --plan   (prints the layout, no connection)
"""
import os
import sys

import discord
from discord import app_commands
from discord.ext import commands

# >>> COLLE TON TOKEN ENTRE LES GUILLEMETS. Ne partage jamais ce fichier une fois rempli. <<<
TOKEN = ""

MODRINTH_URL = "https://modrinth.com/shader/papillon-shaders"
CURSEFORGE_URL = "https://www.curseforge.com/minecraft/shaders/papillon-shaders"
VERIFY_ID = "papillon:verify"

P = discord.Permissions

# name, color, server-wide permissions, shown separately in the member list (top -> bottom)
ROLES = [
    ("Creator", 0x4AA3FF, P(administrator=True), True),
    ("Admin", 0xE74C3C, P(administrator=True), True),
    ("Moderator", 0xE67E22, P(kick_members=True, ban_members=True, moderate_members=True,
                              manage_messages=True, manage_threads=True, manage_nicknames=True,
                              mute_members=True, deafen_members=True, move_members=True,
                              view_audit_log=True), True),
    ("Support", 0x2ECC71, P(manage_threads=True), True),
    ("Developer", 0x3498DB, P(mention_everyone=True, manage_messages=True, manage_threads=True), True),
    ("VIP", 0xF1C40F, P.none(), True),
    ("Beta Tester", 0x1ABC9C, P.none(), True),
    ("Content Creator", 0x9B59B6, P.none(), True),
    ("Updates Ping", 0x7F8C8D, P.none(), False),
    ("Beta Ping", 0x7F8C8D, P.none(), False),
    ("Member", 0x95A5A6, P.none(), False),
]
PING_ROLES = ["Updates Ping", "Beta Ping"]  # members pick these themselves with buttons
ROLE_NAMES = [r[0] for r in ROLES]

# what @everyone may do at most; each channel then narrows it down
EVERYONE_BASE = P(view_channel=True, read_message_history=True, send_messages=True,
                  send_messages_in_threads=True, create_public_threads=True, embed_links=True,
                  attach_files=True, add_reactions=True, use_external_emojis=True,
                  use_application_commands=True, connect=True, speak=True, stream=True,
                  use_voice_activation=True, change_nickname=True)

O = discord.PermissionOverwrite
READ_ONLY = dict(send_messages=False, add_reactions=False, create_public_threads=False,
                 send_messages_in_threads=False)

# access presets for categories: who sees it, who can talk
ACCESS = {
    # visible to everyone, even before accepting the rules; nobody but admins writes
    "public_ro": lambda r, e: {e: O(view_channel=True, **READ_ONLY)},
    # everyone reads (needed for Discord Onboarding), developers + moderators post
    "info": lambda r, e: {e: O(view_channel=True, **READ_ONLY),
                          r["Developer"]: O(view_channel=True, send_messages=True),
                          r["Moderator"]: O(view_channel=True, send_messages=True)},
    # open chat: Discord Onboarding needs channels where @everyone can see and write
    "community": lambda r, e: {e: O(view_channel=True)},
    # support: everyone asks, Support helpers moderate the threads and messages
    "support": lambda r, e: {e: O(view_channel=True),
                             r["Support"]: O(view_channel=True, manage_messages=True, manage_threads=True)},
    # private testing area
    "beta": lambda r, e: {e: O(view_channel=False),
                          r["Beta Tester"]: O(view_channel=True),
                          r["Developer"]: O(view_channel=True),
                          r["Moderator"]: O(view_channel=True)},
    # staff only
    "staff": lambda r, e: {e: O(view_channel=False),
                           r["Moderator"]: O(view_channel=True),
                           r["Support"]: O(view_channel=True),
                           r["Developer"]: O(view_channel=True)},
}

# per-channel tweaks layered on top of the category preset
TWEAKS = {
    # only developers post builds / beta news, testers read and react
    "dev_post": lambda r, e: {r["Beta Tester"]: O(view_channel=True, send_messages=False,
                                                  create_public_threads=False, add_reactions=True),
                              # explicit allow: a developer who is also a tester can still post
                              r["Developer"]: O(view_channel=True, send_messages=True),
                              r["Moderator"]: O(view_channel=True, send_messages=True)},
    # gallery: images and videos, links allowed
    "media": lambda r, e: {e: O(view_channel=True, attach_files=True, embed_links=True)},
    # staff voice: moderators can move/mute people
    "staff_voice": lambda r, e: {r["Moderator"]: O(view_channel=True, connect=True, speak=True,
                                                   mute_members=True, move_members=True)},
    # mod logs: moderators read, only admins (and the bot) write, developers don't see it
    "logs": lambda r, e: {r["Moderator"]: O(view_channel=True, send_messages=False),
                          r["Support"]: O(view_channel=False),
                          r["Developer"]: O(view_channel=False)},
    # VIP lounge: VIPs and Nitro boosters (the booster role is added at build time if it exists)
    "vip": lambda r, e: {e: O(view_channel=False), r["VIP"]: O(view_channel=True)},
}

T = discord.ForumTag
LAYOUT = [
    ("👋 START", "public_ro", [
        dict(kind="text", name="👋・welcome", topic="Welcome to Papillon Shaders!"),
        dict(kind="text", name="📜・rules", topic="Read the server rules."),
    ]),
    ("📢 INFO", "info", [
        dict(kind="text", name="📢・announcements", topic="Releases and important news."),
        dict(kind="text", name="📝・changelog", topic="What changed in each version."),
        dict(kind="text", name="📥・downloads", topic="Official download links. Only download from here."),
        dict(kind="text", name="❓・faq", topic="Frequently asked questions."),
        dict(kind="text", name="🎭・roles", topic="Pick your notification roles with the buttons."),
    ]),
    ("💬 COMMUNITY", "community", [
        dict(kind="text", name="💬・general", topic="Talk about anything Papillon Shaders."),
        dict(kind="text", name="📸・screenshots", topic="Share your screenshots and videos with the shader.",
             slowmode=30, tweak="media"),
        dict(kind="text", name="🎲・off-topic", topic="Everything else."),
        dict(kind="text", name="🤖・bot-commands", topic="Use bot commands here."),
        dict(kind="text", name="💎・vip-lounge", topic="For VIPs and server boosters. Thank you!", tweak="vip"),
    ]),
    ("🛠 SUPPORT", "support", [
        dict(kind="text", name="❔・questions", topic="Any question about the shader, its settings or its features."),
        dict(kind="text", name="🛠・install-help",
             topic="Help installing Iris and the shader. Say your Minecraft version, Iris version and GPU."),
        dict(kind="forum", name="🐛・bug-reports",
             topic="One post per bug: Minecraft version, Iris version, GPU, screenshot.",
             tags=[T(name="Crash", emoji="💥"), T(name="Visual bug", emoji="🎨"),
                   T(name="Performance", emoji="🐢"), T(name="Fixed", emoji="✅", moderated=True)]),
        dict(kind="forum", name="💡・suggestions", topic="One post per idea. Vote with reactions.",
             tags=[T(name="Idea", emoji="💡"), T(name="Planned", emoji="📌", moderated=True),
                   T(name="Done", emoji="✅", moderated=True), T(name="Rejected", emoji="❌", moderated=True)]),
    ]),
    ("🧪 BETA", "beta", [
        dict(kind="text", name="🧪・beta-announcements", topic="News for beta testers.", tweak="dev_post"),
        dict(kind="text", name="📦・beta-builds", topic="Test builds. Do not share outside this server.",
             tweak="dev_post"),
        dict(kind="text", name="🗣・beta-feedback", topic="Feedback on test builds: what looks good, what broke."),
    ]),
    ("🔊 VOICE", "community", [
        dict(kind="voice", name="🔊 General"),
        dict(kind="voice", name="🎮 Gaming"),
    ]),
    ("🛡 STAFF", "staff", [
        dict(kind="text", name="🛡・staff-chat", topic="Staff discussion."),
        dict(kind="text", name="📋・mod-logs", topic="Moderation log.", tweak="logs"),
        dict(kind="voice", name="🛡 Staff Voice", tweak="staff_voice"),
    ]),
]

ONBOARDING_DEFAULTS = ["👋・welcome", "📜・rules", "📢・announcements", "📝・changelog", "📥・downloads",
                       "❓・faq", "🎭・roles", "💬・general", "📸・screenshots", "🎲・off-topic",
                       "❔・questions", "🛠・install-help", "🐛・bug-reports", "💡・suggestions"]

RULES = [
    "Be respectful. No harassment, hate speech or discrimination.",
    "No spam, no advertising, no unsolicited DMs.",
    "Keep content safe for work.",
    "Use the right channel: help in support, bugs in bug-reports, ideas in suggestions.",
    "Only download Papillon Shaders from the official links in downloads.",
    "Papillon Shaders is All Rights Reserved: do not reupload it or reuse its code.",
    "Follow Discord's Terms of Service and Community Guidelines.",
    "Staff decisions are final. Questions? Ask a Moderator.",
]

COLOR = 0x4AA3FF


def embed(title, text):
    return discord.Embed(title=title, description=text, color=COLOR)


def merge(*dicts):
    """Combine overwrite dicts; later values win, unset (None) values never erase earlier ones."""
    out = {}
    for d in dicts:
        for target, ow in d.items():
            base = out.setdefault(target, O())
            for perm, value in ow:
                if value is not None:
                    setattr(base, perm, value)
    return out


class VerifyView(discord.ui.View):
    """Persistent "I accept" button under the rules (still works after a restart)."""

    def __init__(self):
        super().__init__(timeout=None)

    @discord.ui.button(label="I accept the rules", style=discord.ButtonStyle.success, emoji="🦋",
                       custom_id=VERIFY_ID)
    async def accept(self, interaction: discord.Interaction, _):
        role = discord.utils.get(interaction.guild.roles, name="Member")
        if role is None:
            return await interaction.response.send_message("The Member role is missing. Ask an admin.",
                                                           ephemeral=True)
        if role in interaction.user.roles:
            return await interaction.response.send_message("You already have access. 🦋", ephemeral=True)
        await interaction.user.add_roles(role, reason="Accepted the rules")
        await interaction.response.send_message("Welcome to Papillon Shaders! 🦋", ephemeral=True)


class PingView(discord.ui.View):
    """Persistent buttons in the roles channel: click to add / remove a ping role."""

    def __init__(self):
        super().__init__(timeout=None)
        for name, emoji in zip(PING_ROLES, ("📢", "🧪")):
            b = discord.ui.Button(label=name, emoji=emoji, style=discord.ButtonStyle.primary,
                                  custom_id=f"papillon:ping:{name}")
            b.callback = self.toggle(name)
            self.add_item(b)

    @staticmethod
    def toggle(name):
        async def cb(interaction: discord.Interaction):
            role = discord.utils.get(interaction.guild.roles, name=name)
            if role is None:
                return await interaction.response.send_message("Role missing. Ask an admin.", ephemeral=True)
            if role in interaction.user.roles:
                await interaction.user.remove_roles(role, reason="Ping role button")
                await interaction.response.send_message(f"Removed **{name}**.", ephemeral=True)
            else:
                await interaction.user.add_roles(role, reason="Ping role button")
                await interaction.response.send_message(f"Added **{name}**. 🔔", ephemeral=True)
        return cb


class ConfirmView(discord.ui.View):
    def __init__(self, author_id):
        super().__init__(timeout=60)
        self.author_id = author_id
        self.ok = None

    async def interaction_check(self, interaction):
        return interaction.user.id == self.author_id

    @discord.ui.button(label="Yes, delete everything and build", style=discord.ButtonStyle.danger)
    async def yes(self, interaction, _):
        self.ok = True
        await interaction.response.edit_message(content="⏳ Building the server... (about a minute)", view=None)
        self.stop()

    @discord.ui.button(label="Cancel", style=discord.ButtonStyle.secondary)
    async def no(self, interaction, _):
        self.ok = False
        await interaction.response.edit_message(content="Cancelled. Nothing was changed.", view=None)
        self.stop()


async def build(guild: discord.Guild, author: discord.Member):
    errors = []
    me = guild.me

    # 1. wipe: every channel, and roles left by a previous run (same names)
    for ch in list(guild.channels):
        try:
            await ch.delete(reason="Papillon setup: wipe")
        except discord.HTTPException as ex:
            errors.append(f"delete #{ch.name}: {ex}")
    for role in list(guild.roles):
        if role.name in ROLE_NAMES and not role.managed and role < me.top_role:
            try:
                await role.delete(reason="Papillon setup: wipe")
            except discord.HTTPException as ex:
                errors.append(f"delete role {role.name}: {ex}")

    # 2. roles, created bottom-up so Admin ends highest (just under the bot)
    r = {}
    for name, color, perms, hoist in reversed(ROLES):
        r[name] = await guild.create_role(name=name, color=discord.Color(color), permissions=perms,
                                          hoist=hoist, mentionable=name in ("Beta Tester", "Developer"),
                                          reason="Papillon setup")
    # new roles land just above @everyone: put them in the intended order, right under the bot
    top = me.top_role.position
    try:
        await guild.edit_role_positions({r[name]: top - 1 - i for i, name in enumerate(ROLE_NAMES)})
    except discord.HTTPException as ex:
        errors.append(f"role order (move the bot role to the top and run /do again): {ex}")
    e = guild.default_role
    try:
        await e.edit(permissions=EVERYONE_BASE, reason="Papillon setup: safe defaults")
    except discord.HTTPException as ex:
        errors.append(f"@everyone permissions: {ex}")

    # 3. categories and channels (forums wait for Community mode)
    made = {}
    pending_forums = []
    for cat_name, preset, channels in LAYOUT:
        cat_ow = ACCESS[preset](r, e)
        cat = await guild.create_category(cat_name, overwrites=cat_ow, reason="Papillon setup")
        for spec in channels:
            ow = merge(cat_ow, TWEAKS[spec["tweak"]](r, e)) if "tweak" in spec else cat_ow
            if spec.get("tweak") == "vip" and guild.premium_subscriber_role:
                ow = merge(ow, {guild.premium_subscriber_role: O(view_channel=True)})
            kind, name = spec["kind"], spec["name"]
            if kind == "forum":
                pending_forums.append((cat, spec, ow))
                continue
            try:
                if kind == "voice":
                    ch = await guild.create_voice_channel(name, category=cat, overwrites=ow)
                else:
                    ch = await guild.create_text_channel(name, category=cat, overwrites=ow,
                                                         topic=spec.get("topic"),
                                                         slowmode_delay=spec.get("slowmode", 0))
                made[name] = ch
            except discord.HTTPException as ex:
                errors.append(f"create {name}: {ex}")

    rules = made.get("📜・rules")
    logs = made.get("📋・mod-logs")

    # 4. Community mode unlocks forums and announcement channels
    community = "COMMUNITY" in guild.features
    if not community and rules and logs:
        try:
            await guild.edit(community=True, rules_channel=rules, public_updates_channel=logs,
                             verification_level=discord.VerificationLevel.low,
                             explicit_content_filter=discord.ContentFilter.all_members,
                             reason="Papillon setup")
            community = True
        except discord.HTTPException as ex:
            errors.append(f"enable Community (forums became text channels): {ex}")
    elif community and rules and logs:
        try:
            await guild.edit(rules_channel=rules, public_updates_channel=logs, reason="Papillon setup")
        except discord.HTTPException as ex:
            errors.append(f"set rules/updates channels: {ex}")

    ann = made.get("📢・announcements")
    if community and ann:
        try:
            await ann.edit(type=discord.ChannelType.news)
        except discord.HTTPException as ex:
            errors.append(f"announcement channel type: {ex}")

    for cat, spec, ow in pending_forums:
        try:
            if community:
                ch = await guild.create_forum(spec["name"], category=cat, overwrites=ow, topic=spec["topic"],
                                              available_tags=spec["tags"])
            else:
                ch = await guild.create_text_channel(spec["name"], category=cat, overwrites=ow,
                                                     topic=spec["topic"])
            made[spec["name"]] = ch
        except discord.HTTPException as ex:
            errors.append(f"create {spec['name']}: {ex}")

    # 5. Discord Onboarding: default channels (>= 7, of which >= 5 where @everyone can write)
    if community:
        defaults = [made[n] for n in ONBOARDING_DEFAULTS if n in made]

        def opt(title, emoji, desc, chans=(), roles=()):
            return discord.OnboardingPromptOption(title=title, emoji=emoji, description=desc,
                                                  channels=[made[c] for c in chans if c in made],
                                                  roles=[r[x] for x in roles])
        mc = discord.OnboardingPromptType.multiple_choice
        prompts = [  # customization questions shown to new members
            discord.OnboardingPrompt(type=mc, title="What brings you to Papillon Shaders?",
                                     single_select=False, required=False, options=[
                opt("I use the shader", "🦋", "Help, questions and bug reports",
                    ["❔・questions", "🛠・install-help", "🐛・bug-reports"]),
                opt("I share screenshots or videos", "📸", "Show off your shots", ["📸・screenshots"]),
                opt("I have ideas", "💡", "Suggest new features", ["💡・suggestions"]),
                opt("I just want to chat", "💬", "Hang out with the community",
                    ["💬・general", "🎲・off-topic", "🔊 General"]),
            ]),
            discord.OnboardingPrompt(type=mc, title="Which notifications do you want?",
                                     single_select=False, required=False, options=[
                opt("New releases", "📢", "Pinged when a new version is out", roles=["Updates Ping"]),
                opt("Beta builds", "🧪", "Pinged when a test build is available", roles=["Beta Ping"]),
            ]),
        ]
        try:
            await guild.edit_onboarding(prompts=prompts, default_channels=defaults, enabled=True,
                                        reason="Papillon setup")
        except (discord.HTTPException, TypeError) as ex:
            errors.append(f"Onboarding (set it in Server Settings > Onboarding): {ex}")

    # 6. content
    async def post(name, *embeds, view=None):
        ch = made.get(name)
        if ch is None:
            return
        try:
            await ch.send(embeds=list(embeds), view=view)
        except discord.HTTPException as ex:
            errors.append(f"post in {name}: {ex}")

    downloads = made.get("📥・downloads")
    await post("👋・welcome", embed(
        "🦋 Welcome to Papillon Shaders",
        "The official server of **Papillon Shaders**, a realistic and fast shader pack for **Iris** "
        "on Minecraft 1.21.11 and 26.x.\n\n"
        f"1. Read {rules.mention if rules else 'the rules'} and press **I accept the rules** (gives the Member role)\n"
        f"2. Get the shader in {downloads.mention if downloads else 'downloads'}\n"
        "3. Share your screenshots and enjoy!"))
    await post("📜・rules",
               embed("📜 Rules", "\n".join(f"**{i}.** {t}" for i, t in enumerate(RULES, 1))
                     + "\n\nPress the button below to confirm you accept them."),
               view=VerifyView())
    await post("🎭・roles", embed(
        "🎭 Notification roles",
        "**📢 Updates Ping**: get pinged for new releases.\n"
        "**🧪 Beta Ping**: get pinged when a test build is available.\n\nClick again to remove a role."),
        view=PingView())
    await post("📥・downloads", embed(
        "📥 Download Papillon Shaders",
        f"**Modrinth:** {MODRINTH_URL}\n**CurseForge:** {CURSEFORGE_URL}\n\n"
        "Requires **Iris** (not compatible with OptiFine). "
        "Drop the zip **without unzipping it** into `.minecraft/shaderpacks`."))
    await post("📝・changelog", embed(
        "1.0.0 — First release",
        "Soft PCSS shadows, colored shadows through stained glass, volumetric clouds, physical sky, "
        "daytime haze, water with real reflections, reflections through stained glass, "
        "underwater Snell's window and light shafts, colored block light, 4 quality profiles."))
    await post("❓・faq", embed("❓ FAQ", "\n\n".join([
        "**Does it work with OptiFine?**\nNo, Papillon Shaders requires Iris.",
        "**Which Minecraft versions?**\n1.21.11 and 26.x (tested on 26.4).",
        "**My FPS is low.**\nOpen Shader Options and pick the Low or Medium profile.",
        "**I found a bug.**\nOpen a post in bug-reports with your Minecraft version, Iris version, "
        "GPU and a screenshot.",
        "**Can I use it in my videos?**\nYes! Credit and a link are appreciated.",
        "**Can I reupload it or use its code?**\nNo, it is All Rights Reserved."])))
    await post("🧪・beta-announcements", embed(
        "🧪 Beta testers",
        "Test builds land in the builds channel. Please report what you see in beta-feedback, "
        "and do not share builds outside this server."))

    # the person who ran /do gets Creator
    try:
        await author.add_roles(r["Creator"], reason="Ran the Papillon setup")
    except discord.HTTPException as ex:
        errors.append(f"give Admin to {author}: {ex}")
    return errors


intents = discord.Intents.default()
bot = commands.Bot(command_prefix=commands.when_mentioned, intents=intents)


@bot.event
async def setup_hook():
    bot.add_view(VerifyView())
    bot.add_view(PingView())


@bot.event
async def on_ready():
    for g in bot.guilds:
        bot.tree.copy_global_to(guild=g)
        await bot.tree.sync(guild=g)
    print(f"Logged in as {bot.user} on {len(bot.guilds)} server(s). Type /do in your server.")


@bot.event
async def on_guild_join(guild):
    bot.tree.copy_global_to(guild=guild)
    await bot.tree.sync(guild=guild)


@bot.tree.command(name="do", description="Delete all channels and build the Papillon Shaders server")
@app_commands.default_permissions(administrator=True)
@app_commands.guild_only()
async def do(interaction: discord.Interaction):
    if not interaction.user.guild_permissions.administrator:
        return await interaction.response.send_message("Admins only.", ephemeral=True)
    if not interaction.guild.me.guild_permissions.administrator:
        return await interaction.response.send_message(
            "I need the **Administrator** permission, and my role must be at the top of the role list.",
            ephemeral=True)
    view = ConfirmView(interaction.user.id)
    await interaction.response.send_message(
        "⚠️ This will **DELETE EVERY CHANNEL** of this server (and their messages), "
        "then build the Papillon Shaders layout. This cannot be undone.", view=view, ephemeral=True)
    await view.wait()
    if not view.ok:
        return
    errors = await build(interaction.guild, interaction.user)
    report = "✅ Papillon Shaders server is ready! 🦋" if not errors else \
        "⚠️ Done, with problems:\n" + "\n".join(f"- {x}" for x in errors[:20])
    try:
        await interaction.user.send(report)  # the channel /do was typed in no longer exists
    except discord.HTTPException:
        print(report)


def print_plan():
    """Self-check of the layout (no Discord connection)."""
    names = set()
    print("Roles (top -> bottom):", ", ".join(ROLE_NAMES))
    for cat, preset, chans in LAYOUT:
        assert preset in ACCESS, preset
        print(f"\n{cat}  [{preset}]")
        for c in chans:
            assert c["name"] not in names, f"duplicate {c['name']}"
            assert "tweak" not in c or c["tweak"] in TWEAKS, c["tweak"]
            names.add(c["name"])
            print(f"  {c['kind']:6} {c['name']}" + (f"  (+{c['tweak']})" if "tweak" in c else ""))
    assert ROLE_NAMES[0] == "Creator" and all(p in ROLE_NAMES for p in PING_ROLES)
    assert all(n in names for n in ONBOARDING_DEFAULTS)
    for needed in ("📜・rules", "📋・mod-logs", "📢・announcements", "📥・downloads"):
        assert needed in names, needed
    # overwrite merge keeps earlier values that a tweak leaves unset
    m = merge({"x": O(view_channel=False)}, {"x": O(send_messages=True)})
    assert m["x"].view_channel is False and m["x"].send_messages is True


if __name__ == "__main__":
    if "--plan" in sys.argv:
        print_plan()
        sys.exit(0)
    token = TOKEN.strip() or os.getenv("DISCORD_TOKEN")
    if not token:
        sys.exit('Paste your bot token in TOKEN = "" at the top of bot.py first.')
    bot.run(token)
