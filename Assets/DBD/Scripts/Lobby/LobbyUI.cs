using System.Collections.Generic;
using Unity.Netcode;
using UnityEngine;

public class LobbyUI : MonoBehaviour
{
    private enum UIPanel { Main, Store, CharacterSelect }

    private UIPanel currentPanel = UIPanel.Main;
    private Vector2 scrollPos;
    private Vector2 charScrollPos;
    private Vector2 storeScrollPos;
    private string statusMessage = "";
    private bool hasError;
    private string ipAddress = "127.0.0.1";
    private float _scale = 1f;

    private GUIStyle _cardBg;
    private GUIStyle _goldLabel;
    private GUIStyle _feltBox;
    private GUIStyle _chipStyle;
    private GUIStyle _roleBtn;
    private GUIStyle _titleLabel;
    private GUIStyle _sectionLabel;
    private GUIStyle _bigBtn;
    private Texture2D _bgTex;
    private Texture2D _goldBorderTex;
    private Texture2D _cardTex;
    private Texture2D _accentTex;
    private bool _stylesInitialized;

    private Dictionary<string, Texture2D> _texCache = new Dictionary<string, Texture2D>();

    void InitStyles()
    {
        if (_stylesInitialized) return;
        _stylesInitialized = true;

        _scale = Mathf.Clamp(Screen.height / 900f, 0.6f, 1.8f);

        _bgTex = new Texture2D(1, 1);
        _bgTex.SetPixel(0, 0, new Color(0.08f, 0.08f, 0.1f));
        _bgTex.Apply();

        _goldBorderTex = new Texture2D(1, 1);
        _goldBorderTex.SetPixel(0, 0, new Color(0.75f, 0.6f, 0.15f));
        _goldBorderTex.Apply();

        _cardTex = new Texture2D(1, 1);
        _cardTex.SetPixel(0, 0, new Color(0.12f, 0.12f, 0.15f, 0.95f));
        _cardTex.Apply();

        _accentTex = new Texture2D(1, 1);
        _accentTex.SetPixel(0, 0, new Color(0.2f, 0.5f, 0.7f, 0.15f));
        _accentTex.Apply();

        var border = new RectOffset(3, 3, 3, 3);

        _feltBox = new GUIStyle(GUI.skin.box);
        _feltBox.normal.background = _bgTex;
        _feltBox.border = border;
        _feltBox.normal.textColor = Color.white;
        _feltBox.fontSize = Mathf.RoundToInt(14 * _scale);

        _titleLabel = new GUIStyle(GUI.skin.label);
        _titleLabel.normal.textColor = new Color(0.85f, 0.7f, 0.2f);
        _titleLabel.fontSize = Mathf.RoundToInt(26 * _scale);
        _titleLabel.fontStyle = FontStyle.Bold;
        _titleLabel.alignment = TextAnchor.MiddleCenter;

        _goldLabel = new GUIStyle(GUI.skin.label);
        _goldLabel.normal.textColor = new Color(0.85f, 0.7f, 0.2f);
        _goldLabel.fontSize = Mathf.RoundToInt(16 * _scale);
        _goldLabel.fontStyle = FontStyle.Bold;
        _goldLabel.alignment = TextAnchor.MiddleCenter;

        _sectionLabel = new GUIStyle(_goldLabel);
        _sectionLabel.fontSize = Mathf.RoundToInt(14 * _scale);
        _sectionLabel.normal.textColor = new Color(0.7f, 0.7f, 0.8f);
        _sectionLabel.alignment = TextAnchor.MiddleLeft;

        _chipStyle = new GUIStyle(GUI.skin.label);
        _chipStyle.fontSize = Mathf.RoundToInt(13 * _scale);
        _chipStyle.normal.textColor = new Color(0.9f, 0.9f, 0.9f);
        _chipStyle.alignment = TextAnchor.MiddleCenter;

        _cardBg = new GUIStyle(GUI.skin.box);
        _cardBg.normal.background = _cardTex;
        _cardBg.border = new RectOffset(8, 8, 8, 8);

        _roleBtn = new GUIStyle(GUI.skin.button);
        _roleBtn.fontSize = Mathf.RoundToInt(14 * _scale);
        _roleBtn.fontStyle = FontStyle.Bold;

        _bigBtn = new GUIStyle(GUI.skin.button);
        _bigBtn.fontSize = Mathf.RoundToInt(14 * _scale);
        _bigBtn.fontStyle = FontStyle.Bold;
        _bigBtn.normal.textColor = Color.white;
        _bigBtn.hover.textColor = Color.yellow;
    }

    void OnDestroy()
    {
        if (_bgTex != null) Destroy(_bgTex);
        if (_goldBorderTex != null) Destroy(_goldBorderTex);
        if (_cardTex != null) Destroy(_cardTex);
        if (_accentTex != null) Destroy(_accentTex);
        foreach (var t in _texCache.Values)
            if (t != null) Destroy(t);
        _texCache.Clear();
    }

    void OnGUI()
    {
        InitStyles();
        if (LobbyManager.Instance == null) return;

        switch (currentPanel)
        {
            case UIPanel.Main: DrawMainMenu(); break;
            case UIPanel.Store: DrawStore(); break;
            case UIPanel.CharacterSelect: DrawCharacterSelect(); break;
        }
    }

    void MoveCameraTo(UIPanel panel)
    {
        var cc = FindFirstObjectByType<LobbyCameraController>();
        if (cc == null) return;
        switch (panel)
        {
            case UIPanel.Main: cc.MoveToMainMenu(); break;
            case UIPanel.CharacterSelect: cc.MoveToCharacterSelect(); break;
            case UIPanel.Store: cc.MoveToStore(); break;
        }
    }

    Color HexColor(string hex)
    {
        ColorUtility.TryParseHtmlString(hex, out var c);
        return c;
    }

    Texture2D SpriteToTex(Sprite sprite)
    {
        if (sprite == null) return null;
        if (_texCache.TryGetValue(sprite.name, out var cached)) return cached;
        var tex = new Texture2D((int)sprite.rect.width, (int)sprite.rect.height);
        var pixels = sprite.texture.GetPixels(
            (int)sprite.rect.x, (int)sprite.rect.y,
            (int)sprite.rect.width, (int)sprite.rect.height);
        tex.SetPixels(pixels);
        tex.Apply();
        _texCache[sprite.name] = tex;
        return tex;
    }

    CharacterData FindCharacterInCatalog(string name)
    {
        var lm = LobbyManager.Instance;
        if (lm == null) return null;
        foreach (var k in lm.availableKillers)
            if (k.characterName == name) return k;
        foreach (var s in lm.availableSurvivors)
            if (s.characterName == name) return s;
        return null;
    }

    PerkData FindPerk(string name)
    {
        var lm = LobbyManager.Instance;
        if (lm == null) return null;
        foreach (var p in lm.availablePerks)
            if (p.perkName == name) return p;
        return null;
    }

    ItemData FindItem(string name)
    {
        var lm = LobbyManager.Instance;
        if (lm == null) return null;
        foreach (var i in lm.availableItems)
            if (i.itemName == name) return i;
        return null;
    }

    SkinData FindSkin(string name)
    {
        var lm = LobbyManager.Instance;
        if (lm == null) return null;
        foreach (var s in lm.availableSkins)
            if (s.skinName == name) return s;
        return null;
    }

    // ── Panel Sizing ──

    int PanelW => Mathf.RoundToInt(Mathf.Clamp(Screen.width * 0.55f, 460, 900) * _scale);
    int PanelH => Mathf.RoundToInt(Mathf.Clamp(Screen.height * 0.7f, 420, 720) * _scale);

    // ── Draw: Main Menu ──

    void DrawMainMenu()
    {
        var nm = NetworkManager.Singleton;
        int w = PanelW, h = PanelH;
        Rect area = new Rect(Screen.width / 2 - w / 2, Screen.height / 2 - h / 2, w, h);
        GUI.Box(new Rect(area.x - 4, area.y - 4, area.width + 8, area.height + 8), "", _feltBox);
        GUILayout.BeginArea(area);
        GUILayout.BeginVertical();

        GUILayout.Space(14 * _scale);
        GUILabel("V O I D B O U N D", _titleLabel);
        GUILayout.Space(4 * _scale);

        DrawCurrencyBar();
        GUILayout.Space(8 * _scale);

        if (!nm.IsListening)
        {
            DrawConnectSection();
        }
        else
        {
            DrawLobbySection();
        }

        if (!string.IsNullOrEmpty(statusMessage))
        {
            GUILayout.Space(6 * _scale);
            GUI.color = hasError ? Color.red : HexColor("#7FBFFF");
            GUILabel(statusMessage, _chipStyle);
            GUI.color = Color.white;
        }

        GUILayout.EndVertical();
        GUILayout.EndArea();
    }

    void DrawCurrencyBar()
    {
        var inv = PlayerInventory.Instance;
        if (inv == null) return;
        GUILayout.BeginHorizontal();
        GUILayout.FlexibleSpace();
        var barStyle = new GUIStyle(_cardBg);
        barStyle.normal.textColor = Color.white;
        barStyle.fontSize = Mathf.RoundToInt(12 * _scale);
        barStyle.alignment = TextAnchor.MiddleLeft;
        GUILayout.Box("  BP: " + inv.bloodpoints.ToString("N0") + "     Shards: " + inv.shards.ToString("N0"), barStyle, GUILayout.Width(280 * _scale), GUILayout.Height(28 * _scale));
        GUILayout.FlexibleSpace();
        GUILayout.EndHorizontal();
    }

    void DrawConnectSection()
    {
        var nm = NetworkManager.Singleton;
        GUILayout.Space(20 * _scale);
        GUILabel("Connect to a game", _sectionLabel);
        GUILayout.Space(10 * _scale);
        GUILayout.BeginHorizontal();
        GUILayout.FlexibleSpace();
        GUILayout.Label("IP:", GUILayout.Width(24 * _scale));
        ipAddress = GUILayout.TextField(ipAddress, GUILayout.Width(160 * _scale));
        GUILayout.Space(8 * _scale);
        if (GUILayout.Button("  HOST  ", GUILayout.Height(38 * _scale), GUILayout.Width(110 * _scale)))
        {
            SetTransportAddress(ipAddress);
            nm.StartHost();
            LobbyManager.Instance.RegisterMessageHandlers();
            statusMessage = "Starting host...";
        }
        if (GUILayout.Button("  JOIN  ", GUILayout.Height(38 * _scale), GUILayout.Width(110 * _scale)))
        {
            SetTransportAddress(ipAddress);
            nm.StartClient();
            LobbyManager.Instance.RegisterMessageHandlers();
            statusMessage = "Joining...";
        }
        GUILayout.FlexibleSpace();
        GUILayout.EndHorizontal();
    }

    // ── Draw: In-Lobby ──

    void DrawLobbySection()
    {
        var nm = NetworkManager.Singleton;
        var lm = LobbyManager.Instance;
        ulong myId = nm.LocalClientId;

        DrawRoleButtons();
        GUILayout.Space(8 * _scale);

        DrawEquippedLoadout();
        GUILayout.Space(8 * _scale);

        DrawNavButtons();
        GUILayout.Space(6 * _scale);

        DrawPlayerList();
        GUILayout.Space(8 * _scale);

        DrawReadyButton();
    }

    void DrawRoleButtons()
    {
        var nm = NetworkManager.Singleton;
        var lm = LobbyManager.Instance;
        ulong myId = nm.LocalClientId;
        bool alreadyKiller = lm.IsKiller(myId);
        bool someoneElseIsKiller = false;
        foreach (var c in nm.ConnectedClientsList)
        {
            if (c.ClientId != myId && lm.IsKiller(c.ClientId))
                someoneElseIsKiller = true;
        }

        GUILayout.BeginHorizontal();
        GUILayout.FlexibleSpace();

        GUI.enabled = !alreadyKiller && !someoneElseIsKiller;

        string killerLabel = someoneElseIsKiller ? "KILLER (taken)" : "KILLER";
        if (GUILayout.Button(killerLabel, GUILayout.Height(34 * _scale), GUILayout.Width(130 * _scale)))
            lm.SendSetRole(0);
        GUI.enabled = true;

        GUILayout.Space(8 * _scale);

        if (GUILayout.Button("SURVIVOR", GUILayout.Height(34 * _scale), GUILayout.Width(130 * _scale)))
            lm.SendSetRole(1);

        GUILayout.Space(8 * _scale);

        if (GUILayout.Button("SPECTATOR", GUILayout.Height(34 * _scale), GUILayout.Width(130 * _scale)))
            lm.SendSetRole(2);

        GUILayout.FlexibleSpace();
        GUILayout.EndHorizontal();
    }

    void DrawEquippedLoadout()
    {
        var lm = LobbyManager.Instance;
        ulong myId = NetworkManager.Singleton.LocalClientId;
        bool isKiller = lm.IsKiller(myId);
        CharacterRole role = isKiller ? CharacterRole.Killer : CharacterRole.Survivor;
        var loadout = PlayerLoadout.Instance.GetLoadout(role);

        GUILabel("— Loadout —", _sectionLabel);
        GUILayout.Space(6 * _scale);

        GUILayout.BeginHorizontal();
        GUILayout.FlexibleSpace();

        var charData = FindCharacterInCatalog(loadout.characterName);
        Texture2D portraitTex = charData != null && charData.portrait != null ? SpriteToTex(charData.portrait) : null;

        // Character portrait card (larger)
        GUILayout.BeginVertical(GUILayout.Width(140 * _scale));
        var portraitCard = new GUIStyle(_cardBg);
        portraitCard.normal.textColor = Color.white;
        portraitCard.alignment = TextAnchor.UpperCenter;
        Rect pr = GUILayoutUtility.GetRect(140 * _scale, 160 * _scale);
        GUI.Box(pr, "", portraitCard);
        if (portraitTex != null)
        {
            float aspect = (float)portraitTex.width / portraitTex.height;
            float pw = pr.width - 8;
            float ph = pw / aspect;
            if (ph > pr.height * 0.7f) { ph = pr.height * 0.7f; pw = ph * aspect; }
            float px = pr.x + (pr.width - pw) / 2;
            float py = pr.y + 6;
            GUI.DrawTexture(new Rect(px, py, pw, ph), portraitTex);
        }
        GUI.Label(new Rect(pr.x + 4, pr.yMax - 22, pr.width - 8, 18),
            loadout.characterName, new GUIStyle(_chipStyle) { fontSize = Mathf.RoundToInt(11 * _scale) });
        GUILayout.Space(160 * _scale);
        GUILayout.EndVertical();

        GUILayout.Space(10 * _scale);

        // Item card
        GUILayout.BeginVertical(GUILayout.Width(110 * _scale));
        var itemCard = new GUIStyle(_cardBg);
        itemCard.normal.textColor = Color.white;
        itemCard.alignment = TextAnchor.UpperCenter;
        Rect ir = GUILayoutUtility.GetRect(110 * _scale, 130 * _scale);
        GUI.Box(ir, "", itemCard);
        GUI.Label(new Rect(ir.x + 4, ir.y + 4, ir.width - 8, 16),
            "ITEM", new GUIStyle(_goldLabel) { fontSize = Mathf.RoundToInt(10 * _scale), normal = { textColor = HexColor("#7FFF7F") } });
        var itemData = FindItem(loadout.itemName);
        Texture2D itemTex = itemData != null && itemData.icon != null ? SpriteToTex(itemData.icon) : null;
        if (itemTex != null)
        {
            float ia = (float)itemTex.width / itemTex.height;
            float iw = ir.width - 16;
            float ih = iw / ia;
            if (ih > 50 * _scale) { ih = 50 * _scale; iw = ih * ia; }
            GUI.DrawTexture(new Rect(ir.x + (ir.width - iw) / 2, ir.y + 24, iw, ih), itemTex);
        }
        string itemName = string.IsNullOrEmpty(loadout.itemName) || loadout.itemName == "Empty" ? "None" : loadout.itemName;
        GUI.Label(new Rect(ir.x + 4, ir.yMax - 20, ir.width - 8, 16),
            itemName, new GUIStyle(_chipStyle) { fontSize = Mathf.RoundToInt(10 * _scale) });
        GUILayout.Space(130 * _scale);
        GUILayout.EndVertical();

        GUILayout.Space(10 * _scale);

        // Skin card
        GUILayout.BeginVertical(GUILayout.Width(110 * _scale));
        var skinCard = new GUIStyle(_cardBg);
        skinCard.normal.textColor = Color.white;
        skinCard.alignment = TextAnchor.UpperCenter;
        Rect sr = GUILayoutUtility.GetRect(110 * _scale, 130 * _scale);
        GUI.Box(sr, "", skinCard);
        GUI.Label(new Rect(sr.x + 4, sr.y + 4, sr.width - 8, 16),
            "SKIN", new GUIStyle(_goldLabel) { fontSize = Mathf.RoundToInt(10 * _scale), normal = { textColor = HexColor("#FF7F7F") } });
        var skinData = FindSkin(loadout.skinName);
        Texture2D skinTex = skinData != null && skinData.icon != null ? SpriteToTex(skinData.icon) : null;
        if (skinTex != null)
        {
            float sa = (float)skinTex.width / skinTex.height;
            float sw = sr.width - 16;
            float sh = sw / sa;
            if (sh > 50 * _scale) { sh = 50 * _scale; sw = sh * sa; }
            GUI.DrawTexture(new Rect(sr.x + (sr.width - sw) / 2, sr.y + 24, sw, sh), skinTex);
        }
        string skinName = string.IsNullOrEmpty(loadout.skinName) || loadout.skinName == "Default" ? "Default" : loadout.skinName;
        GUI.Label(new Rect(sr.x + 4, sr.yMax - 20, sr.width - 8, 16),
            skinName, new GUIStyle(_chipStyle) { fontSize = Mathf.RoundToInt(10 * _scale) });
        GUILayout.Space(130 * _scale);
        GUILayout.EndVertical();

        GUILayout.Space(10 * _scale);

        // Perk grid (2x2)
        DrawPerkGrid(loadout.perkNames, 130 * _scale);

        GUILayout.FlexibleSpace();
        GUILayout.EndHorizontal();
    }

    void DrawPerkGrid(string[] perkNames, float size)
    {
        GUILayout.BeginVertical();
        GUILabel("PERKS", new GUIStyle(_goldLabel) { fontSize = Mathf.RoundToInt(10 * _scale), normal = { textColor = HexColor("#7FBFFF") } });
        for (int row = 0; row < 2; row++)
        {
            GUILayout.BeginHorizontal();
            for (int col = 0; col < 2; col++)
            {
                int idx = row * 2 + col;
                string pName = (perkNames != null && idx < perkNames.Length && !string.IsNullOrEmpty(perkNames[idx]) && perkNames[idx] != "Empty")
                    ? perkNames[idx] : "Empty";
                var perkData = FindPerk(pName);
                Texture2D perkTex = perkData != null && perkData.icon != null ? SpriteToTex(perkData.icon) : null;

                var perkCard = new GUIStyle(_cardBg);
                perkCard.normal.textColor = Color.white;
                perkCard.alignment = TextAnchor.UpperCenter;
                Rect perkRect = GUILayoutUtility.GetRect(size / 2, size / 2);
                GUI.Box(perkRect, "", perkCard);
                if (perkTex != null)
                {
                    float pa = (float)perkTex.width / perkTex.height;
                    float pw = perkRect.width - 10;
                    float ph = pw / pa;
                    if (ph > perkRect.height - 20) { ph = perkRect.height - 20; pw = ph * pa; }
                    GUI.DrawTexture(new Rect(perkRect.x + (perkRect.width - pw) / 2, perkRect.y + 4, pw, ph), perkTex);
                }
                GUI.Label(new Rect(perkRect.x + 2, perkRect.yMax - 14, perkRect.width - 4, 12),
                    pName == "Empty" ? "" : pName, new GUIStyle(_chipStyle) { fontSize = Mathf.RoundToInt(8 * _scale) });
                GUILayout.Space(size / 2);
            }
            GUILayout.EndHorizontal();
        }
        GUILayout.EndVertical();
    }

    void DrawNavButtons()
    {
        GUILayout.BeginHorizontal();
        GUILayout.FlexibleSpace();

        if (GUILayout.Button("CHARACTER SELECT", GUILayout.Height(32 * _scale), GUILayout.Width(180 * _scale)))
        {
            currentPanel = UIPanel.CharacterSelect;
            MoveCameraTo(UIPanel.CharacterSelect);
        }
        GUILayout.Space(12 * _scale);
        if (GUILayout.Button("STORE", GUILayout.Height(32 * _scale), GUILayout.Width(120 * _scale)))
        {
            currentPanel = UIPanel.Store;
            MoveCameraTo(UIPanel.Store);
        }

        GUILayout.FlexibleSpace();
        GUILayout.EndHorizontal();
    }

    void DrawReadyButton()
    {
        var lm = LobbyManager.Instance;
        ulong myId = NetworkManager.Singleton.LocalClientId;
        bool isReady = lm.IsReady(myId);

        if (GUILayout.Button(isReady ? "READY (unready)" : "READY", GUILayout.Height(36 * _scale)))
            lm.SendToggleReady();

        bool allReady = lm.AllPlayersReady();
        GUI.enabled = NetworkManager.Singleton.IsHost && allReady;
        if (GUILayout.Button("START GAME", GUILayout.Height(42 * _scale)))
            lm.SendStartGame();
        GUI.enabled = true;

        if (NetworkManager.Singleton.IsHost && !allReady && lm.GetPlayerCount() >= 1)
        {
            GUI.enabled = false;
            GUILayout.Button("Waiting for all players...", GUILayout.Height(28 * _scale));
            GUI.enabled = true;
        }
    }

    void DrawPlayerList()
    {
        var nm = NetworkManager.Singleton;
        var lm = LobbyManager.Instance;
        GUILabel("— Players —", _sectionLabel);

        foreach (var client in nm.ConnectedClientsList)
        {
            ulong cid = client.ClientId;
            string role = lm.GetRoleString(cid);
            bool ready = lm.IsReady(cid);
            string marker = ready ? "[READY]" : "[...]";
            bool isMe = cid == nm.LocalClientId;
            string meTag = isMe ? " (you)" : "";

            GUILayout.BeginHorizontal();
            GUILayout.Space(20 * _scale);
            var col = GUI.color;
            GUI.color = ready ? HexColor("#7FFF7F") : HexColor("#AAAAAA");
            GUILabel($"  {marker}  Player {cid}{meTag}  -  {role}", _chipStyle);
            GUI.color = col;
            GUILayout.FlexibleSpace();
            GUILayout.EndHorizontal();
        }
    }

    // ── Draw: Character Select ──

    void DrawCharacterSelect()
    {
        var nm = NetworkManager.Singleton;
        var lm = LobbyManager.Instance;
        int w = Mathf.RoundToInt(PanelW * 1.4f), h = PanelH;
        Rect area = new Rect(Screen.width / 2 - w / 2, Screen.height / 2 - h / 2, w, h);
        GUI.Box(new Rect(area.x - 4, area.y - 4, area.width + 8, area.height + 8), "", _feltBox);
        GUILayout.BeginArea(area);
        GUILayout.BeginVertical();

        GUILayout.Space(10 * _scale);
        GUILabel("CHARACTER SELECT", _titleLabel);

        ulong localId = nm.LocalClientId;
        bool isKiller = lm.IsKiller(localId);
        GUILabel(isKiller ? "Choose your Killer" : "Choose your Survivor", _chipStyle);
        DrawCurrencyBar();
        GUILayout.Space(6 * _scale);

        charScrollPos = GUILayout.BeginScrollView(charScrollPos, GUILayout.Height(h - 160 * _scale));

        List<CharacterData> chars;
        if (isKiller) chars = new List<CharacterData>(lm.availableKillers);
        else chars = new List<CharacterData>(lm.availableSurvivors);

        GUILayout.BeginHorizontal();
        GUILayout.FlexibleSpace();
        for (int i = 0; i < chars.Count; i++)
        {
            var c = chars[i];
            bool owned = OwnsCharacter(c.characterName, c.role);
            bool selected = lm.GetCharacterIndex(localId) == i;

            DrawCharacterCard(c, owned, selected, i, lm);
            GUILayout.Space(12 * _scale);
        }
        GUILayout.FlexibleSpace();
        GUILayout.EndHorizontal();

        GUILayout.EndScrollView();
        GUILayout.Space(8 * _scale);

        if (GUILayout.Button("Back", GUILayout.Height(32 * _scale)))
        {
            currentPanel = UIPanel.Main;
            MoveCameraTo(UIPanel.Main);
        }

        GUILayout.EndVertical();
        GUILayout.EndArea();
    }

    void DrawCharacterCard(CharacterData c, bool owned, bool selected, int index, LobbyManager lm)
    {
        float cardW = 180 * _scale;
        float cardH = 300 * _scale;

        var bgStyle = new GUIStyle(_cardBg);
        if (selected)
        {
            var selTex = new Texture2D(1, 1);
            selTex.SetPixel(0, 0, new Color(0.15f, 0.3f, 0.5f, 0.8f));
            selTex.Apply();
            bgStyle.normal.background = selTex;
        }

        GUILayout.BeginVertical(bgStyle, GUILayout.Width(cardW), GUILayout.Height(cardH));

        // Portrait
        Texture2D portraitTex = c.portrait != null ? SpriteToTex(c.portrait) : null;
        if (portraitTex != null)
        {
            float aspect = (float)portraitTex.width / portraitTex.height;
            float pw = cardW - 12;
            float ph = pw / aspect;
            if (ph > 120 * _scale) { ph = 120 * _scale; pw = ph * aspect; }
            GUI.DrawTexture(GUILayoutUtility.GetRect(pw, ph), portraitTex, ScaleMode.ScaleToFit);
        }
        else
        {
            GUILayout.Box("", GUILayout.Width(cardW - 12), GUILayout.Height(100 * _scale));
        }

        GUILayout.Space(4);
        GUILabel(c.characterName, new GUIStyle(_goldLabel) { fontSize = Mathf.RoundToInt(13 * _scale) });

        if (selected)
        {
            var selStyle = new GUIStyle(_chipStyle);
            selStyle.normal.textColor = HexColor("#7FBFFF");
            selStyle.fontStyle = FontStyle.Bold;
            GUILabel("SELECTED", selStyle);
        }

        GUILayout.Space(4);

        if (owned)
        {
            if (!selected && GUILayout.Button("Select", GUILayout.Height(28 * _scale)))
                lm.SendSelectCharacter(index);
        }
        else
        {
            GUILabel(c.bloodpointCost.ToString("N0") + " BP", new GUIStyle(_chipStyle) { fontSize = Mathf.RoundToInt(11 * _scale) });
            if (GUILayout.Button("Purchase", GUILayout.Height(24 * _scale)))
                BuyCharacter(c);
        }

        GUILayout.EndVertical();
    }

    // ── Draw: Store ──

    void DrawStore()
    {
        var lm = LobbyManager.Instance;
        var inv = PlayerInventory.Instance;
        int w = Mathf.RoundToInt(PanelW * 1.3f), h = PanelH;
        Rect area = new Rect(Screen.width / 2 - w / 2, Screen.height / 2 - h / 2, w, h);
        GUI.Box(new Rect(area.x - 4, area.y - 4, area.width + 8, area.height + 8), "", _feltBox);
        GUILayout.BeginArea(area);
        GUILayout.BeginVertical();

        GUILayout.Space(10 * _scale);
        GUILabel("STORE", _titleLabel);

        DrawCurrencyBar();
        GUILayout.Space(6 * _scale);

        storeScrollPos = GUILayout.BeginScrollView(storeScrollPos, GUILayout.Height(h - 130 * _scale));

        DrawStoreSection("Killers", lm.availableKillers, inv.ownedKillers, "Killer",
            (c) => c.characterName, (c) => c.bloodpointCost, (c) => c.shardCost,
            (c) => (c as CharacterData)?.portrait);
        GUILayout.Space(8 * _scale);
        DrawStoreSection("Survivors", lm.availableSurvivors, inv.ownedSurvivors, "Survivor",
            (c) => c.characterName, (c) => c.bloodpointCost, (c) => c.shardCost,
            (c) => (c as CharacterData)?.portrait);
        GUILayout.Space(8 * _scale);
        DrawStoreSectionItems("Items", lm.availableItems, inv.ownedItems);
        GUILayout.Space(8 * _scale);
        DrawStoreSectionSkins("Skins", lm.availableSkins, inv.ownedSkins);

        GUILayout.EndScrollView();
        GUILayout.Space(8 * _scale);

        if (GUILayout.Button("Back", GUILayout.Height(32 * _scale)))
        {
            currentPanel = UIPanel.Main;
            MoveCameraTo(UIPanel.Main);
        }

        GUILayout.EndVertical();
        GUILayout.EndArea();
    }

    void DrawStoreSection<T>(string label, List<T> items, List<string> owned, string ownedList,
        System.Func<T, string> getName, System.Func<T, int> getBP, System.Func<T, int> getShards,
        System.Func<T, Sprite> getIcon = null) where T : ScriptableObject
    {
        var inv = PlayerInventory.Instance;
        GUILabel($"— {label} —", _sectionLabel);
        if (items == null || items.Count == 0) { GUILabel("  (none available)", _chipStyle); return; }

        foreach (var item in items)
        {
            if (item == null) continue;
            string name = getName(item);
            bool isOwned = owned.Contains(name);

            GUILayout.BeginHorizontal();
            GUILayout.Space(20 * _scale);

            // Icon
            if (getIcon != null)
            {
                Sprite iconSprite = getIcon(item);
                Texture2D iconTex = iconSprite != null ? SpriteToTex(iconSprite) : null;
                if (iconTex != null)
                    GUILayout.Box(iconTex, GUILayout.Width(32 * _scale), GUILayout.Height(32 * _scale));
                else
                    GUILayout.Space(36 * _scale);
            }

            GUILabel(name, _chipStyle);

            if (isOwned)
                GUILabel("OWNED", new GUIStyle(_chipStyle) { normal = { textColor = HexColor("#7FFF7F") } });
            else
            {
                int bp = getBP(item);
                int sh = getShards(item);
                GUILabel(bp.ToString("N0") + " BP / " + sh.ToString("N0") + " Shards", new GUIStyle(_chipStyle) { fontSize = Mathf.RoundToInt(11 * _scale) });
                if (GUILayout.Button("Buy", GUILayout.Height(24 * _scale), GUILayout.Width(70 * _scale)))
                {
                    if (inv.Spend(bp, sh))
                    {
                        inv.UnlockItem(name, ownedList);
                        statusMessage = "Purchased " + name + "!";
                    }
                    else
                        statusMessage = "Not enough currency!";
                }
            }
            GUILayout.FlexibleSpace();
            GUILayout.EndHorizontal();
        }
    }

    void DrawStoreSectionItems(string label, List<ItemData> items, List<string> owned)
    {
        var inv = PlayerInventory.Instance;
        GUILabel($"— {label} —", _sectionLabel);
        if (items == null || items.Count == 0) { GUILabel("  (none available)", _chipStyle); return; }

        foreach (var item in items)
        {
            if (item == null) continue;
            bool isOwned = owned.Contains(item.itemName);

            GUILayout.BeginHorizontal();
            GUILayout.Space(20 * _scale);

            Texture2D iconTex = item.icon != null ? SpriteToTex(item.icon) : null;
            if (iconTex != null)
                GUILayout.Box(iconTex, GUILayout.Width(32 * _scale), GUILayout.Height(32 * _scale));
            else
                GUILayout.Space(36 * _scale);

            GUILabel("[" + item.category + "] " + item.itemName, _chipStyle);

            if (isOwned)
                GUILabel("OWNED", new GUIStyle(_chipStyle) { normal = { textColor = HexColor("#7FFF7F") } });
            else
            {
                GUILabel(item.bloodpointCost.ToString("N0") + " BP / " + item.shardCost.ToString("N0") + " Shards", new GUIStyle(_chipStyle) { fontSize = Mathf.RoundToInt(11 * _scale) });
                if (GUILayout.Button("Buy", GUILayout.Height(24 * _scale), GUILayout.Width(70 * _scale)))
                {
                    if (inv.Spend(item.bloodpointCost, item.shardCost))
                    {
                        inv.UnlockItem(item.itemName, "Item");
                        statusMessage = "Purchased " + item.itemName + "!";
                    }
                    else
                        statusMessage = "Not enough currency!";
                }
            }
            GUILayout.FlexibleSpace();
            GUILayout.EndHorizontal();
        }
    }

    void DrawStoreSectionSkins(string label, List<SkinData> skins, List<string> owned)
    {
        var inv = PlayerInventory.Instance;
        GUILabel($"— {label} —", _sectionLabel);
        if (skins == null || skins.Count == 0) { GUILabel("  (none available)", _chipStyle); return; }

        foreach (var skin in skins)
        {
            if (skin == null) continue;
            bool isOwned = owned.Contains(skin.skinName);
            string charInfo = skin.character != null ? " (" + skin.character.characterName + ")" : "";

            GUILayout.BeginHorizontal();
            GUILayout.Space(20 * _scale);

            Texture2D iconTex = skin.icon != null ? SpriteToTex(skin.icon) : null;
            if (iconTex != null)
                GUILayout.Box(iconTex, GUILayout.Width(32 * _scale), GUILayout.Height(32 * _scale));
            else
                GUILayout.Space(36 * _scale);

            GUILabel(skin.skinName + charInfo, _chipStyle);

            if (isOwned)
                GUILabel("OWNED", new GUIStyle(_chipStyle) { normal = { textColor = HexColor("#7FFF7F") } });
            else
            {
                GUILabel(skin.bloodpointCost.ToString("N0") + " BP / " + skin.shardCost.ToString("N0") + " Shards", new GUIStyle(_chipStyle) { fontSize = Mathf.RoundToInt(11 * _scale) });
                if (GUILayout.Button("Buy", GUILayout.Height(24 * _scale), GUILayout.Width(70 * _scale)))
                {
                    if (inv.Spend(skin.bloodpointCost, skin.shardCost))
                    {
                        inv.UnlockItem(skin.skinName, "Skin");
                        statusMessage = "Purchased " + skin.skinName + "!";
                    }
                    else
                        statusMessage = "Not enough currency!";
                }
            }
            GUILayout.FlexibleSpace();
            GUILayout.EndHorizontal();
        }
    }

    bool OwnsCharacter(string name, CharacterRole role)
    {
        var inv = PlayerInventory.Instance;
        return role == CharacterRole.Killer ? inv.ownedKillers.Contains(name) : inv.ownedSurvivors.Contains(name);
    }

    void BuyCharacter(CharacterData c)
    {
        var inv = PlayerInventory.Instance;
        if (!inv.Spend(c.bloodpointCost, c.shardCost))
        {
            statusMessage = "Not enough currency!";
            return;
        }
        string list = c.role == CharacterRole.Killer ? "Killer" : "Survivor";
        inv.UnlockItem(c.characterName, list);
        statusMessage = "Purchased " + c.characterName + "!";
    }

    void SetTransportAddress(string ip)
    {
        var transport = NetworkManager.Singleton.NetworkConfig.NetworkTransport;
        if (transport is Unity.Netcode.Transports.UTP.UnityTransport utp)
        {
            if (string.IsNullOrWhiteSpace(ip)) ip = "127.0.0.1";
            utp.SetConnectionData(ip, 7777);
        }
    }

    void GUILabel(string text, GUIStyle style)
    {
        GUILayout.Label(text, style);
    }
}
