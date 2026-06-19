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

    void OnGUI()
    {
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

    void DrawMainMenu()
    {
        var nm = NetworkManager.Singleton;
        int w = 380, h = 460;
        Rect area = new Rect(Screen.width / 2 - w / 2, Screen.height / 2 - h / 2, w, h);
        GUILayout.BeginArea(area, GUI.skin.box);
        GUILayout.BeginVertical();

        GUILayout.Space(8);
        GUILayout.Label("VOIDBOUND — Lobby", GUI.skin.box, GUILayout.Height(32));
        GUILayout.Space(8);

        if (!nm.IsListening)
        {
            GUILayout.Label("Connect to play:", GUILayout.Height(22));
            GUILayout.BeginHorizontal();
            GUILayout.Label("IP:", GUILayout.Width(24));
            ipAddress = GUILayout.TextField(ipAddress, GUILayout.Width(140));
            GUILayout.Space(10);
            if (GUILayout.Button("Host", GUILayout.Height(30), GUILayout.Width(80)))
            {
                SetTransportAddress(ipAddress);
                nm.StartHost();
                LobbyManager.Instance.RegisterMessageHandlers();
                statusMessage = "Hosting lobby...";
            }
            if (GUILayout.Button("Join", GUILayout.Height(30), GUILayout.Width(80)))
            {
                SetTransportAddress(ipAddress);
                nm.StartClient();
                LobbyManager.Instance.RegisterMessageHandlers();
                statusMessage = "Joining lobby...";
            }
            GUILayout.EndHorizontal();
        }
        else
        {
            bool isHost = nm.IsHost;
            ulong myId = nm.LocalClientId;
            string role = LobbyManager.Instance.GetRoleString(myId);

            GUILayout.Label($"You: {role}   |   Players: {LobbyManager.Instance.GetPlayerCount()}/5");
            GUILayout.Space(4);

            GUILayout.BeginHorizontal();
            bool alreadyKiller = LobbyManager.Instance.IsKiller(myId);
            bool someoneElseIsKiller = false;
            foreach (var c in nm.ConnectedClientsList)
            {
                if (c.ClientId != myId && LobbyManager.Instance.IsKiller(c.ClientId))
                    someoneElseIsKiller = true;
            }

            GUI.enabled = !alreadyKiller && !someoneElseIsKiller;
            if (GUILayout.Button("KILLER", GUILayout.Height(28)))
            {
                LobbyManager.Instance.SendSetRole(0);
            }
            GUI.enabled = true;
            if (GUILayout.Button("SURVIVOR", GUILayout.Height(28)))
            {
                LobbyManager.Instance.SendSetRole(1);
            }
            if (GUILayout.Button("SPECTATOR", GUILayout.Height(28)))
            {
                LobbyManager.Instance.SendSetRole(2);
            }
            GUI.enabled = true;
            GUILayout.EndHorizontal();

            GUILayout.Space(4);

            if (GUILayout.Button("Character Select", GUILayout.Height(36)))
            {
                currentPanel = UIPanel.CharacterSelect;
                MoveCameraTo(UIPanel.CharacterSelect);
            }

            if (GUILayout.Button("Store", GUILayout.Height(36)))
            {
                currentPanel = UIPanel.Store;
                MoveCameraTo(UIPanel.Store);
            }

            GUILayout.Space(10);

            bool isReady = LobbyManager.Instance.IsReady(nm.LocalClientId);

            if (GUILayout.Button(isReady ? "✓ READY (click to unready)" : "Click to Ready", GUILayout.Height(36)))
            {
                LobbyManager.Instance.SendToggleReady();
            }

            GUILayout.Space(4);

            bool allReady = LobbyManager.Instance.AllPlayersReady();
            if (isHost && allReady)
            {
                if (GUILayout.Button("START GAME", GUILayout.Height(44)))
                {
                    LobbyManager.Instance.SendStartGame();
                }
            }
            else if (isHost)
            {
                GUI.enabled = false;
                GUILayout.Button("Waiting for all players to ready...", GUILayout.Height(44));
                GUI.enabled = true;
            }

            GUILayout.Space(10);
            DrawPlayerList();

            if (GUILayout.Button("Disconnect", GUILayout.Height(28)))
            {
                nm.Shutdown();
                statusMessage = "Disconnected.";
            }
        }

        if (!string.IsNullOrEmpty(statusMessage))
        {
            GUI.color = hasError ? Color.red : Color.green;
            GUILayout.Label(statusMessage);
            GUI.color = Color.white;
        }

        GUILayout.EndVertical();
        GUILayout.EndArea();
    }

    void DrawPlayerList()
    {
        var nm = NetworkManager.Singleton;
        GUILayout.Label("--- Players ---", GUI.skin.box);

        foreach (var client in nm.ConnectedClientsList)
        {
            ulong cid = client.ClientId;
            string role = LobbyManager.Instance.GetRoleString(cid);
            bool ready = LobbyManager.Instance.IsReady(cid);
            int charIdx = LobbyManager.Instance.GetCharacterIndex(cid);

            string marker = ready ? "✓" : "○";
            GUILayout.BeginHorizontal();
            GUILayout.Label($"  {marker}  Client {cid}  [{role}]", GUILayout.Width(220));
            GUILayout.EndHorizontal();
        }
    }

    void DrawCharacterSelect()
    {
        var nm = NetworkManager.Singleton;
        var lm = LobbyManager.Instance;
        int w = 680, h = 500;
        Rect area = new Rect(Screen.width / 2 - w / 2, Screen.height / 2 - h / 2, w, h);
        GUILayout.BeginArea(area, GUI.skin.box);
        GUILayout.BeginVertical();

        GUILayout.Space(8);
        GUILayout.Label("SELECT CHARACTER", GUI.skin.box, GUILayout.Height(28));

        ulong localId = nm.LocalClientId;
        bool isKiller = lm.IsKiller(localId);

        GUILayout.Space(4);
        GUILayout.Label(isKiller ? "You are the KILLER — choose your killer" : "You are a SURVIVOR — choose your survivor");

        scrollPos = GUILayout.BeginScrollView(scrollPos, GUILayout.Height(340));

        List<CharacterData> chars;
        if (isKiller) chars = new List<CharacterData>(lm.availableKillers);
        else chars = new List<CharacterData>(lm.availableSurvivors);

        GUILayout.BeginHorizontal();
        for (int i = 0; i < chars.Count; i++)
        {
            var c = chars[i];
            bool owned = OwnsCharacter(c.characterName, c.role);
            bool selected = lm.GetCharacterIndex(localId) == i;

            GUILayout.BeginVertical(GUI.skin.box, GUILayout.Width(180), GUILayout.Height(300));

            if (c.portrait != null)
            {
                var tex = c.portrait.texture;
                if (tex != null)
                    GUILayout.Box(tex, GUILayout.Width(160), GUILayout.Height(120));
            }
            GUILayout.Label(c.characterName, GUI.skin.box);
            GUILayout.Label(c.role.ToString(), GUILayout.Height(18));

            if (selected) GUILayout.Label("<< SELECTED >>", GUILayout.Height(18));

            if (owned)
            {
                if (!selected && GUILayout.Button("Select", GUILayout.Height(28)))
                {
                    lm.SendSelectCharacter(i);
                }
            }
            else
            {
                GUILayout.Label($"Cost: {c.bloodpointCost} BP");
                if (GUILayout.Button("Buy", GUILayout.Height(24)))
                {
                    BuyCharacter(c);
                }
            }

            GUILayout.EndVertical();
            GUILayout.Space(6);
        }
        GUILayout.EndHorizontal();

        GUILayout.EndScrollView();
        GUILayout.Space(6);

        if (GUILayout.Button("Back to Lobby", GUILayout.Height(30)))
        {
            currentPanel = UIPanel.Main;
            MoveCameraTo(UIPanel.Main);
        }

        GUILayout.EndVertical();
        GUILayout.EndArea();
    }

    void DrawStore()
    {
        var lm = LobbyManager.Instance;
        var inv = PlayerInventory.Instance;
        int w = 680, h = 500;
        Rect area = new Rect(Screen.width / 2 - w / 2, Screen.height / 2 - h / 2, w, h);
        GUILayout.BeginArea(area, GUI.skin.box);
        GUILayout.BeginVertical();

        GUILayout.Space(8);
        GUILayout.Label("STORE", GUI.skin.box, GUILayout.Height(28));
        GUILayout.Label($"Bloodpoints: {inv.bloodpoints}  |  Shards: {inv.shards}");
        GUILayout.Space(4);

        storeScrollPos = GUILayout.BeginScrollView(storeScrollPos, GUILayout.Height(360));

        DrawStoreSection("Killers", lm.availableKillers, inv.ownedKillers, "Killer", (c) => c.characterName, (c) => c.bloodpointCost, (c) => c.shardCost);
        GUILayout.Space(8);
        DrawStoreSection("Survivors", lm.availableSurvivors, inv.ownedSurvivors, "Survivor", (c) => c.characterName, (c) => c.bloodpointCost, (c) => c.shardCost);
        GUILayout.Space(8);
        DrawStoreSectionItems("Items", lm.availableItems, inv.ownedItems);
        GUILayout.Space(8);
        DrawStoreSectionSkins("Skins", lm.availableSkins, inv.ownedSkins);

        GUILayout.EndScrollView();
        GUILayout.Space(6);

        if (GUILayout.Button("Back to Lobby", GUILayout.Height(30)))
        {
            currentPanel = UIPanel.Main;
            MoveCameraTo(UIPanel.Main);
        }

        GUILayout.EndVertical();
        GUILayout.EndArea();
    }

    void DrawStoreSection<T>(string label, List<T> items, List<string> owned, string ownedList, System.Func<T, string> getName, System.Func<T, int> getBP, System.Func<T, int> getShards) where T : ScriptableObject
    {
        var storeInv = PlayerInventory.Instance;
        bool hasItems = items != null && items.Count > 0;
        GUILayout.Label($"--- {label} ---", GUI.skin.box);
        if (!hasItems) { GUILayout.Label("  (none available)"); return; }

        foreach (var item in items)
        {
            if (item == null) continue;
            string name = getName(item);
            bool isOwned = owned.Contains(name);
            GUILayout.BeginHorizontal();
            GUILayout.Label($"  {name}", GUILayout.Width(160));
            if (isOwned)
                GUILayout.Label("OWNED", GUILayout.Width(80));
            else
            {
                int bp = getBP(item);
                int sh = getShards(item);
                GUILayout.Label($"  {bp} BP  /  {sh} Shards", GUILayout.Width(150));
                if (GUILayout.Button("Buy", GUILayout.Height(22), GUILayout.Width(60)))
                {
                    if (storeInv.Spend(bp, sh))
                    {
                        storeInv.UnlockItem(name, ownedList);
                        statusMessage = $"Purchased {name}!";
                    }
                    else
                        statusMessage = "Not enough currency!";
                }
            }
            GUILayout.EndHorizontal();
        }
    }

    void DrawStoreSectionItems(string label, List<ItemData> items, List<string> owned)
    {
        GUILayout.Label($"--- {label} ---", GUI.skin.box);
        if (items == null || items.Count == 0) { GUILayout.Label("  (none available)"); return; }

        foreach (var item in items)
        {
            if (item == null) continue;
            bool isOwned = owned.Contains(item.itemName);
            GUILayout.BeginHorizontal();
            GUILayout.Label($"  [{item.category}] {item.itemName}", GUILayout.Width(200));
            if (isOwned)
                GUILayout.Label("OWNED", GUILayout.Width(60));
            else
            {
                GUILayout.Label($"  {item.bloodpointCost} BP  /  {item.shardCost} Shards", GUILayout.Width(150));
                if (GUILayout.Button("Buy", GUILayout.Height(22), GUILayout.Width(60)))
                {
                    if (PlayerInventory.Instance.Spend(item.bloodpointCost, item.shardCost))
                    {
                        PlayerInventory.Instance.UnlockItem(item.itemName, "Item");
                        statusMessage = $"Purchased {item.itemName}!";
                    }
                    else
                        statusMessage = "Not enough currency!";
                }
            }
            GUILayout.EndHorizontal();
        }
    }

    void DrawStoreSectionSkins(string label, List<SkinData> skins, List<string> owned)
    {
        GUILayout.Label($"--- {label} ---", GUI.skin.box);
        if (skins == null || skins.Count == 0) { GUILayout.Label("  (none available)"); return; }

        foreach (var skin in skins)
        {
            if (skin == null) continue;
            bool isOwned = owned.Contains(skin.skinName);
            string charInfo = skin.character != null ? $" ({skin.character.characterName})" : "";
            GUILayout.BeginHorizontal();
            GUILayout.Label($"  {skin.skinName}{charInfo}", GUILayout.Width(220));
            if (isOwned)
                GUILayout.Label("OWNED", GUILayout.Width(60));
            else
            {
                GUILayout.Label($"  {skin.bloodpointCost} BP  /  {skin.shardCost} Shards", GUILayout.Width(150));
                if (GUILayout.Button("Buy", GUILayout.Height(22), GUILayout.Width(60)))
                {
                    if (PlayerInventory.Instance.Spend(skin.bloodpointCost, skin.shardCost))
                    {
                        PlayerInventory.Instance.UnlockItem(skin.skinName, "Skin");
                        statusMessage = $"Purchased {skin.skinName}!";
                    }
                    else
                        statusMessage = "Not enough currency!";
                }
            }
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
}
