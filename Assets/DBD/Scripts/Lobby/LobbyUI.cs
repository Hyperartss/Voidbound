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

    private GUIStyle _cardBg;
    private GUIStyle _goldLabel;
    private GUIStyle _feltBox;
    private GUIStyle _chipStyle;
    private GUIStyle _roleBtn;
    private Texture2D _feltTex;
    private Texture2D _goldBorderTex;
    private Texture2D _cardTex;
    private bool _stylesInitialized;

    void InitStyles()
    {
        if (_stylesInitialized) return;
        _stylesInitialized = true;

        _feltTex = new Texture2D(1, 1);
        _feltTex.SetPixel(0, 0, new Color(0.12f, 0.25f, 0.08f));
        _feltTex.Apply();

        _goldBorderTex = new Texture2D(1, 1);
        _goldBorderTex.SetPixel(0, 0, new Color(0.85f, 0.7f, 0.15f));
        _goldBorderTex.Apply();

        _cardTex = new Texture2D(1, 1);
        _cardTex.SetPixel(0, 0, new Color(0f, 0f, 0f, 0.85f));
        _cardTex.Apply();

        var goldBorder = new RectOffset(3, 3, 3, 3);

        _feltBox = new GUIStyle(GUI.skin.box);
        _feltBox.normal.background = _feltTex;
        _feltBox.border = goldBorder;
        _feltBox.normal.textColor = Color.white;
        _feltBox.fontSize = 14;

        _goldLabel = new GUIStyle(GUI.skin.label);
        _goldLabel.normal.textColor = new Color(0.95f, 0.8f, 0.2f);
        _goldLabel.fontSize = 16;
        _goldLabel.fontStyle = FontStyle.Bold;
        _goldLabel.alignment = TextAnchor.MiddleCenter;

        _chipStyle = new GUIStyle(_goldLabel);
        _chipStyle.fontSize = 12;
        _chipStyle.normal.textColor = new Color(0.9f, 0.9f, 0.9f);

        _cardBg = new GUIStyle(GUI.skin.box);
        _cardBg.normal.background = _cardTex;
        _cardBg.border = new RectOffset(6, 6, 6, 6);

        _roleBtn = new GUIStyle(GUI.skin.button);
        _roleBtn.fontSize = 14;
        _roleBtn.fontStyle = FontStyle.Bold;
    }

    void OnDestroy()
    {
        if (_feltTex != null) Destroy(_feltTex);
        if (_goldBorderTex != null) Destroy(_goldBorderTex);
        if (_cardTex != null) Destroy(_cardTex);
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

    void DrawMainMenu()
    {
        var nm = NetworkManager.Singleton;
        int w = 480, h = 520;
        Rect area = new Rect(Screen.width / 2 - w / 2, Screen.height / 2 - h / 2, w, h);
        GUI.Box(new Rect(area.x - 4, area.y - 4, area.width + 8, area.height + 8), "", _feltBox);
        GUILayout.BeginArea(area);
        GUILayout.BeginVertical();

        GUILayout.Space(12);
        GUILabel("♦  V O I D B O U N D  ♦", _goldLabel);
        GUILabel("— Casino Lobby —", _chipStyle);
        GUILayout.Space(8);

        DrawCurrencyBar();

        GUILayout.Space(8);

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
            GUILayout.Space(6);
            GUI.color = hasError ? Color.red : HexColor("#7FFF7F");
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
        GUILabel("🪙 BP: " + inv.bloodpoints, _chipStyle);
        GUILayout.Space(16);
        GUILabel("💎 Shards: " + inv.shards, _chipStyle);
        GUILayout.FlexibleSpace();
        GUILayout.EndHorizontal();
    }

    void DrawConnectSection()
    {
        GUILayout.Space(10);
        GUILabel("Place your bet — Host or Join", _chipStyle);
        GUILayout.Space(4);
        GUILayout.BeginHorizontal();
        GUILayout.FlexibleSpace();
        GUILayout.Label("IP:", GUILayout.Width(20));
        ipAddress = GUILayout.TextField(ipAddress, GUILayout.Width(130));
        GUILayout.Space(6);
        if (GUILayout.Button("♦ HOST", GUILayout.Height(34), GUILayout.Width(90)))
        {
            SetTransportAddress(ipAddress);
            nm.StartHost();
            LobbyManager.Instance.RegisterMessageHandlers();
            statusMessage = "Dealing the cards...";
        }
        if (GUILayout.Button("♠ JOIN", GUILayout.Height(34), GUILayout.Width(90)))
        {
            SetTransportAddress(ipAddress);
            nm.StartClient();
            LobbyManager.Instance.RegisterMessageHandlers();
            statusMessage = "Taking a seat...";
        }
        GUILayout.FlexibleSpace();
        GUILayout.EndHorizontal();
    }

    void DrawLobbySection()
    {
        var nm = NetworkManager.Singleton;
        var lm = LobbyManager.Instance;
        ulong myId = nm.LocalClientId;
        string role = lm.GetRoleString(myId);

        GUILabel($"Table: {lm.GetPlayerCount()}/5 players     Your Hand: {role}", _chipStyle);
        GUILayout.Space(6);

        DrawRoleButtons();
        GUILayout.Space(6);
        DrawEquippedCards();
        GUILayout.Space(6);
        DrawNavButtons();
        GUILayout.Space(6);
        DrawPlayerList();
        GUILayout.Space(6);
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
        if (GUILayout.Button("♠ KILLER", GUILayout.Height(30), GUILayout.Width(105)))
            lm.SendSetRole(0);
        GUI.enabled = true;

        GUILayout.Space(6);

        if (GUILayout.Button("♥ SURVIVOR", GUILayout.Height(30), GUILayout.Width(105)))
            lm.SendSetRole(1);

        GUILayout.Space(6);

        if (GUILayout.Button("♦ SPECTATOR", GUILayout.Height(30), GUILayout.Width(105)))
            lm.SendSetRole(2);

        GUILayout.FlexibleSpace();
        GUILayout.EndHorizontal();
    }

    void DrawEquippedCards()
    {
        var lm = LobbyManager.Instance;
        ulong myId = NetworkManager.Singleton.LocalClientId;
        bool isKiller = lm.IsKiller(myId);
        CharacterRole role = isKiller ? CharacterRole.Killer : CharacterRole.Survivor;
        var loadout = PlayerLoadout.Instance.GetLoadout(role);

        GUILabel("— Your Cards —", _goldLabel);
        GUILayout.Space(4);

        Rect lastRect = GUILayoutUtility.GetLastRect();
        float cardW = 100;
        float cardH = 130;
        float gap = 8;
        float totalW = cardW * 4 + gap * 3;
        float startX = (Screen.width / 2 - 480 / 2) + (480 - totalW) / 2;

        GUILayout.BeginHorizontal();
        GUILayout.FlexibleSpace();
        DrawCard("Character", loadout.characterName, HexColor("#FFD700"), 100, 130);
        DrawCard("Item", string.IsNullOrEmpty(loadout.itemName) ? "None" : loadout.itemName, HexColor("#7FFF7F"), 100, 130);
        DrawCard("Skin", string.IsNullOrEmpty(loadout.skinName) ? "Default" : loadout.skinName, HexColor("#FF7F7F"), 100, 130);
        DrawCard("Perks", loadout.perkNames != null ? string.Join("\n", loadout.perkNames) : "Empty", HexColor("#7FBFFF"), 100, 130);
        GUILayout.FlexibleSpace();
        GUILayout.EndHorizontal();
    }

    void DrawCard(string label, string content, Color accent, float w, float h)
    {
        var style = new GUIStyle(_cardBg);
        style.normal.textColor = Color.white;
        style.fontSize = 11;
        style.alignment = TextAnchor.UpperCenter;
        style.wordWrap = true;

        var labelStyle = new GUIStyle(_goldLabel);
        labelStyle.fontSize = 11;
        labelStyle.normal.textColor = accent;

        GUILayout.BeginVertical(GUILayout.Width(w), GUILayout.Height(h));
        Rect cardRect = GUILayoutUtility.GetRect(w, h);
        GUI.Box(cardRect, "", style);

        Rect labelRect = new Rect(cardRect.x + 4, cardRect.y + 4, cardRect.width - 8, 18);
        GUI.Label(labelRect, label, labelStyle);

        Rect lineRect = new Rect(cardRect.x + 4, labelRect.yMax + 2, cardRect.width - 8, 2);
        GUI.Box(lineRect, "", new GUIStyle { normal = new GUIStyleState { background = _goldBorderTex } });

        Rect contentRect = new Rect(cardRect.x + 6, lineRect.yMax + 4, cardRect.width - 12, cardRect.height - labelRect.height - 16);
        GUI.Label(contentRect, content, new GUIStyle(style) { fontSize = 10, alignment = TextAnchor.UpperLeft });

        GUILayout.Space(h);
        GUILayout.EndVertical();
        GUILayout.Space(8);
    }

    void DrawNavButtons()
    {
        GUILayout.BeginHorizontal();
        GUILayout.FlexibleSpace();

        if (GUILayout.Button("Character Select", GUILayout.Height(32), GUILayout.Width(140)))
        {
            currentPanel = UIPanel.CharacterSelect;
            MoveCameraTo(UIPanel.CharacterSelect);
        }
        GUILayout.Space(10);
        if (GUILayout.Button("Store", GUILayout.Height(32), GUILayout.Width(100)))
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

        if (GUILayout.Button(isReady ? "✓ ALL IN (unready)" : "♦ All In ♦", GUILayout.Height(34)))
            lm.SendToggleReady();

        bool allReady = lm.AllPlayersReady();
        if (NetworkManager.Singleton.IsHost && allReady)
        {
            if (GUILayout.Button("♠ DEAL — START GAME ♠", GUILayout.Height(42)))
                lm.SendStartGame();
        }
        else if (NetworkManager.Singleton.IsHost)
        {
            GUI.enabled = false;
            GUILayout.Button("Waiting for all players to go All-In...", GUILayout.Height(34));
            GUI.enabled = true;
        }
    }

    void DrawPlayerList()
    {
        var nm = NetworkManager.Singleton;
        var lm = LobbyManager.Instance;
        GUILabel("— At the Table —", _goldLabel);

        foreach (var client in nm.ConnectedClientsList)
        {
            ulong cid = client.ClientId;
            string role = lm.GetRoleString(cid);
            bool ready = lm.IsReady(cid);
            string marker = ready ? "✓" : "○";

            string suit = "♠";
            if (role == "SURVIVOR") suit = "♥";
            else if (role == "SPECTATOR") suit = "♦";

            GUILayout.BeginHorizontal();
            GUILayout.Space(20);
            var col = GUI.color;
            GUI.color = ready ? HexColor("#7FFF7F") : HexColor("#CCCCCC");
            GUILabel($"  {marker}  {suit} Player {cid}  [{role}]", _chipStyle);
            GUI.color = col;
            GUILayout.FlexibleSpace();
            GUILayout.EndHorizontal();
        }
    }

    void DrawCharacterSelect()
    {
        var nm = NetworkManager.Singleton;
        var lm = LobbyManager.Instance;
        int w = 720, h = 520;
        Rect area = new Rect(Screen.width / 2 - w / 2, Screen.height / 2 - h / 2, w, h);
        GUI.Box(new Rect(area.x - 4, area.y - 4, area.width + 8, area.height + 8), "", _feltBox);
        GUILayout.BeginArea(area);
        GUILayout.BeginVertical();

        GUILayout.Space(10);
        GUILabel("♠  Choose Your Card  ♥", _goldLabel);

        ulong localId = nm.LocalClientId;
        bool isKiller = lm.IsKiller(localId);
        GUILabel(isKiller ? "Pick your Killer" : "Pick your Survivor", _chipStyle);

        DrawCurrencyBar();
        GUILayout.Space(4);

        charScrollPos = GUILayout.BeginScrollView(charScrollPos, GUILayout.Height(340));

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
            GUILayout.Space(8);
        }
        GUILayout.FlexibleSpace();
        GUILayout.EndHorizontal();

        GUILayout.EndScrollView();
        GUILayout.Space(6);

        if (GUILayout.Button("Back to Table", GUILayout.Height(30)))
        {
            currentPanel = UIPanel.Main;
            MoveCameraTo(UIPanel.Main);
        }

        GUILayout.EndVertical();
        GUILayout.EndArea();
    }

    void DrawCharacterCard(CharacterData c, bool owned, bool selected, int index, LobbyManager lm)
    {
        float cardW = 160;
        float cardH = 280;

        var bgStyle = new GUIStyle(_cardBg);
        if (selected)
        {
            var selTex = new Texture2D(1, 1);
            selTex.SetPixel(0, 0, new Color(0.15f, 0.4f, 0.1f, 0.9f));
            selTex.Apply();
            bgStyle.normal.background = selTex;
        }

        GUILayout.BeginVertical(bgStyle, GUILayout.Width(cardW), GUILayout.Height(cardH));

        if (c.portrait != null && c.portrait.texture != null)
            GUILayout.Box(c.portrait.texture, GUILayout.Width(cardW - 8), GUILayout.Height(100));

        GUILabel(c.characterName, new GUIStyle(_goldLabel) { fontSize = 13 });

        string suit = c.role == CharacterRole.Killer ? "♠" : "♥";
        GUILabel($"{suit} {c.role}", _chipStyle);

        if (selected)
        {
            var selStyle = new GUIStyle(_chipStyle);
            selStyle.normal.textColor = HexColor("#7FFF7F");
            GUILabel("<< IN HAND >>", selStyle);
        }

        if (owned)
        {
            if (!selected && GUILayout.Button("Play Card", GUILayout.Height(26)))
                lm.SendSelectCharacter(index);
        }
        else
        {
            GUILabel($"Buy: {c.bloodpointCost} BP", _chipStyle);
            if (GUILayout.Button("Purchase", GUILayout.Height(24)))
                BuyCharacter(c);
        }

        GUILayout.EndVertical();
    }

    void DrawStore()
    {
        var lm = LobbyManager.Instance;
        var inv = PlayerInventory.Instance;
        int w = 720, h = 520;
        Rect area = new Rect(Screen.width / 2 - w / 2, Screen.height / 2 - h / 2, w, h);
        GUI.Box(new Rect(area.x - 4, area.y - 4, area.width + 8, area.height + 8), "", _feltBox);
        GUILayout.BeginArea(area);
        GUILayout.BeginVertical();

        GUILayout.Space(10);
        GUILabel("♦  C A S I N O  S H O P  ♦", _goldLabel);

        DrawCurrencyBar();
        GUILayout.Space(4);

        storeScrollPos = GUILayout.BeginScrollView(storeScrollPos, GUILayout.Height(370));

        DrawStoreSection("Killers", lm.availableKillers, inv.ownedKillers, "Killer", (c) => c.characterName, (c) => c.bloodpointCost, (c) => c.shardCost);
        GUILayout.Space(6);
        DrawStoreSection("Survivors", lm.availableSurvivors, inv.ownedSurvivors, "Survivor", (c) => c.characterName, (c) => c.bloodpointCost, (c) => c.shardCost);
        GUILayout.Space(6);
        DrawStoreSectionItems("Items", lm.availableItems, inv.ownedItems);
        GUILayout.Space(6);
        DrawStoreSectionSkins("Skins", lm.availableSkins, inv.ownedSkins);

        GUILayout.EndScrollView();
        GUILayout.Space(6);

        if (GUILayout.Button("Back to Table", GUILayout.Height(30)))
        {
            currentPanel = UIPanel.Main;
            MoveCameraTo(UIPanel.Main);
        }

        GUILayout.EndVertical();
        GUILayout.EndArea();
    }

    void DrawStoreSection<T>(string label, List<T> items, List<string> owned, string ownedList, System.Func<T, string> getName, System.Func<T, int> getBP, System.Func<T, int> getShards) where T : ScriptableObject
    {
        GUILabel($"— {label} —", _goldLabel);
        if (items == null || items.Count == 0) { GUILabel("  (none available)", _chipStyle); return; }

        foreach (var item in items)
        {
            if (item == null) continue;
            string name = getName(item);
            bool isOwned = owned.Contains(name);
            GUILayout.BeginHorizontal();
            GUILayout.Space(20);
            GUILabel($"  {name}", _chipStyle);
            if (isOwned)
                GUILabel("OWNED", new GUIStyle(_chipStyle) { normal = { textColor = HexColor("#7FFF7F") } });
            else
            {
                int bp = getBP(item);
                int sh = getShards(item);
                GUILabel($"  {bp}🪙 / {sh}💎", _chipStyle);
                if (GUILayout.Button("Buy", GUILayout.Height(22), GUILayout.Width(60)))
                {
                    if (inv.Spend(bp, sh))
                    {
                        inv.UnlockItem(name, ownedList);
                        statusMessage = $"Purchased {name}!";
                    }
                    else
                        statusMessage = "Not enough chips!";
                }
            }
            GUILayout.FlexibleSpace();
            GUILayout.EndHorizontal();
        }
    }

    void DrawStoreSectionItems(string label, List<ItemData> items, List<string> owned)
    {
        GUILabel($"— {label} —", _goldLabel);
        if (items == null || items.Count == 0) { GUILabel("  (none available)", _chipStyle); return; }

        var inv = PlayerInventory.Instance;
        foreach (var item in items)
        {
            if (item == null) continue;
            bool isOwned = owned.Contains(item.itemName);
            GUILayout.BeginHorizontal();
            GUILayout.Space(20);
            GUILabel($"  [{item.category}] {item.itemName}", _chipStyle);
            if (isOwned)
                GUILabel("OWNED", new GUIStyle(_chipStyle) { normal = { textColor = HexColor("#7FFF7F") } });
            else
            {
                GUILabel($"  {item.bloodpointCost}🪙 / {item.shardCost}💎", _chipStyle);
                if (GUILayout.Button("Buy", GUILayout.Height(22), GUILayout.Width(60)))
                {
                    if (inv.Spend(item.bloodpointCost, item.shardCost))
                    {
                        inv.UnlockItem(item.itemName, "Item");
                        statusMessage = $"Purchased {item.itemName}!";
                    }
                    else
                        statusMessage = "Not enough chips!";
                }
            }
            GUILayout.FlexibleSpace();
            GUILayout.EndHorizontal();
        }
    }

    void DrawStoreSectionSkins(string label, List<SkinData> skins, List<string> owned)
    {
        GUILabel($"— {label} —", _goldLabel);
        if (skins == null || skins.Count == 0) { GUILabel("  (none available)", _chipStyle); return; }

        var inv = PlayerInventory.Instance;
        foreach (var skin in skins)
        {
            if (skin == null) continue;
            bool isOwned = owned.Contains(skin.skinName);
            string charInfo = skin.character != null ? $" ({skin.character.characterName})" : "";
            GUILayout.BeginHorizontal();
            GUILayout.Space(20);
            GUILabel($"  {skin.skinName}{charInfo}", _chipStyle);
            if (isOwned)
                GUILabel("OWNED", new GUIStyle(_chipStyle) { normal = { textColor = HexColor("#7FFF7F") } });
            else
            {
                GUILabel($"  {skin.bloodpointCost}🪙 / {skin.shardCost}💎", _chipStyle);
                if (GUILayout.Button("Buy", GUILayout.Height(22), GUILayout.Width(60)))
                {
                    if (inv.Spend(skin.bloodpointCost, skin.shardCost))
                    {
                        inv.UnlockItem(skin.skinName, "Skin");
                        statusMessage = $"Purchased {skin.skinName}!";
                    }
                    else
                        statusMessage = "Not enough chips!";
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
            statusMessage = "Not enough chips!";
            return;
        }
        string list = c.role == CharacterRole.Killer ? "Killer" : "Survivor";
        inv.UnlockItem(c.characterName, list);
        statusMessage = $"Purchased {c.characterName}!";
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
