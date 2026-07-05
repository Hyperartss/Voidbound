using System.Collections.Generic;
using Unity.Netcode;
using UnityEngine;
using UnityEngine.SceneManagement;

public enum LobbyState { MainMenu, Queue, CharacterSelect, Starting }

public class LobbyManager : MonoBehaviour
{
    public static LobbyManager Instance { get; private set; }

    [Header("Settings")]
    public int maxPlayers = 5;
    public string[] availableMaps = new[] { "TestMap" };

    [Header("Catalog (assign in inspector)")]
    public List<KillerData> availableKillers = new List<KillerData>();
    public List<SurvivorData> availableSurvivors = new List<SurvivorData>();
    public List<ItemData> availableItems = new List<ItemData>();
    public List<PerkData> availablePerks = new List<PerkData>();
    public List<SkinData> availableSkins = new List<SkinData>();

    [HideInInspector] public LobbyState lobbyState = LobbyState.MainMenu;

    private Dictionary<ulong, bool> _readyStates = new Dictionary<ulong, bool>();
    private Dictionary<ulong, CharacterRole> _roles = new Dictionary<ulong, CharacterRole>();
    private Dictionary<ulong, int> _charIndices = new Dictionary<ulong, int>();
    private int _pendingRole = -1;

    private const string MsgToggleReady = "Lobby_ToggleReady";
    private const string MsgSelectChar = "Lobby_SelectChar";
    private const string MsgStartGame = "Lobby_StartGame";
    private const string MsgStateSync = "Lobby_StateSync";
    private const string MsgSetRole = "Lobby_SetRole";

    void Awake()
    {
        if (Instance != null && Instance != this) { Destroy(gameObject); return; }
        Instance = this;

        if (availableKillers.Count == 0 && availableSurvivors.Count == 0)
        {
            LoadCatalogsFromResources();
        }
    }

    private void LoadCatalogsFromResources()
    {
        if (Resources.LoadAll<KillerData>("GameData") is { Length: > 0 } killers)
            availableKillers = new List<KillerData>(killers);
        if (Resources.LoadAll<SurvivorData>("GameData") is { Length: > 0 } survivors)
            availableSurvivors = new List<SurvivorData>(survivors);
        if (Resources.LoadAll<ItemData>("GameData") is { Length: > 0 } items)
            availableItems = new List<ItemData>(items);
        if (Resources.LoadAll<PerkData>("GameData") is { Length: > 0 } perks)
            availablePerks = new List<PerkData>(perks);
        if (Resources.LoadAll<SkinData>("GameData") is { Length: > 0 } skins)
            availableSkins = new List<SkinData>(skins);
        Debug.Log($"[LobbyManager] Loaded catalogs from Resources: {availableKillers.Count} killers, {availableSurvivors.Count} survivors, {availableItems.Count} items, {availablePerks.Count} perks, {availableSkins.Count} skins");
    }

    void Start()
    {
        var nm = NetworkManager.Singleton;
        if (nm != null)
        {
            nm.OnClientConnectedCallback += OnClientConnected;
            nm.OnClientDisconnectCallback += OnClientDisconnect;

            if (nm.IsServer)
            {
                foreach (var client in nm.ConnectedClientsList)
                {
                    ulong clientId = client.ClientId;
                    if (!_readyStates.ContainsKey(clientId))
                        _readyStates[clientId] = false;
                    if (!_roles.ContainsKey(clientId))
                        _roles[clientId] = CharacterRole.Spectator;
                    if (!_charIndices.ContainsKey(clientId))
                        _charIndices[clientId] = 0;

                    SyncFullStateToClient(clientId);
                }
            }
        }
        RegisterMessageHandlers();
    }

    public void RegisterMessageHandlers()
    {
        var nm = NetworkManager.Singleton;
        if (nm == null)
        {
            LogDebug("[RegisterMessageHandlers] NetworkManager.Singleton is null");
            return;
        }
        var cm = nm.CustomMessagingManager;
        if (cm == null)
        {
            LogDebug("[RegisterMessageHandlers] CustomMessagingManager is null");
            return;
        }
        LogDebug($"[RegisterMessageHandlers] Registering handlers. IsServer={nm.IsServer}, ClientId={nm.LocalClientId}");
        cm.RegisterNamedMessageHandler(MsgToggleReady, HandleToggleReady);
        cm.RegisterNamedMessageHandler(MsgSelectChar, HandleSelectCharacter);
        cm.RegisterNamedMessageHandler(MsgStartGame, HandleStartGame);
        cm.RegisterNamedMessageHandler(MsgStateSync, HandleStateSync);
        cm.RegisterNamedMessageHandler(MsgSetRole, HandleSetRole);

        var startHandler = FindFirstObjectByType<LobbyStartHandler>();
        if (startHandler != null) startHandler.RegisterMessageHandlers();
    }

    void OnDestroy()
    {
        var nm = NetworkManager.Singleton;
        if (nm != null)
        {
            nm.OnClientConnectedCallback -= OnClientConnected;
            nm.OnClientDisconnectCallback -= OnClientDisconnect;
        }
    }

    void OnClientConnected(ulong clientId)
    {
        LogDebug($"[OnClientConnected] Client connected: {clientId}. IsServer={NetworkManager.Singleton.IsServer}");
        RegisterMessageHandlers();
        if (!NetworkManager.Singleton.IsServer) return;
        _readyStates[clientId] = false;
        _charIndices[clientId] = 0;
        if (_pendingRole >= 0)
        {
            _roles[clientId] = (CharacterRole)_pendingRole;
            LogDebug($"[OnClientConnected] Applied pending role {_roles[clientId]} to client {clientId}");
            _pendingRole = -1;
        }
        else
            _roles[clientId] = CharacterRole.Spectator;

        SyncFullStateToClient(clientId);
    }

    void OnClientDisconnect(ulong clientId)
    {
        _readyStates.Remove(clientId);
        _roles.Remove(clientId);
        _charIndices.Remove(clientId);
    }

    void SyncFullStateToClient(ulong targetId)
    {
        if (targetId == NetworkManager.Singleton.LocalClientId) return;
        var writer = new FastBufferWriter(1024, Unity.Collections.Allocator.Temp);
        var ids = new List<ulong>(_roles.Keys);
        writer.WriteValueSafe(ids.Count);
        foreach (var id in ids)
        {
            writer.WriteValueSafe(id);
            writer.WriteValueSafe((int)_roles[id]);
            writer.WriteValueSafe(_charIndices.TryGetValue(id, out int ci) ? ci : 0);
            writer.WriteValueSafe(_readyStates.TryGetValue(id, out bool r) && r);
        }
        NetworkManager.Singleton.CustomMessagingManager.SendNamedMessage(MsgStateSync, targetId, writer, NetworkDelivery.ReliableFragmentedSequenced);
    }

    void HandleStateSync(ulong senderId, FastBufferReader reader)
    {
        if (!reader.TryBeginRead(4)) return;
        reader.ReadValueSafe(out int count);
        LogDebug($"[HandleStateSync] Received state sync from {senderId}. Count={count}");
        _readyStates.Clear();
        _roles.Clear();
        _charIndices.Clear();
        for (int i = 0; i < count; i++)
        {
            reader.ReadValueSafe(out ulong cid);
            reader.ReadValueSafe(out int role);
            reader.ReadValueSafe(out int charIdx);
            reader.ReadValueSafe(out bool ready);
            _roles[cid] = (CharacterRole)role;
            _charIndices[cid] = charIdx;
            _readyStates[cid] = ready;
            LogDebug($"  Player {cid}: Role={_roles[cid]}, Ready={_readyStates[cid]}");
        }
    }

    void HandleToggleReady(ulong senderId, FastBufferReader reader)
    {
        if (!NetworkManager.Singleton.IsServer) return;
        _readyStates[senderId] = !_readyStates.TryGetValue(senderId, out bool r) || !r;
        LogDebug($"[HandleToggleReady] Player {senderId} ready set to {_readyStates[senderId]}");
        BroadcastPlayerState(senderId);
        bool allReady = AllPlayersReady();
        bool bothRoles = HasBothRoles();
        LogDebug($"[HandleToggleReady] AllPlayersReady={allReady}, HasBothRoles={bothRoles}");
        if (allReady && bothRoles)
            SendStartGame();
    }

    void HandleSelectCharacter(ulong senderId, FastBufferReader reader)
    {
        if (!NetworkManager.Singleton.IsServer) return;
        if (reader.TryBeginRead(4))
        {
            reader.ReadValueSafe(out int charIdx);
            _charIndices[senderId] = charIdx;
            BroadcastPlayerState(senderId);
        }
    }

    void HandleSetRole(ulong senderId, FastBufferReader reader)
    {
        if (!NetworkManager.Singleton.IsServer) return;
        if (reader.TryBeginRead(4))
        {
            reader.ReadValueSafe(out int role);
            LogDebug($"[HandleSetRole] Player {senderId} requested role {role}");
            // 0=Killer, 1=Survivor, 2=Spectator
            if (role == 0 && !_roles.ContainsValue(CharacterRole.Killer))
                _roles[senderId] = CharacterRole.Killer;
            else if (role == 1)
                _roles[senderId] = CharacterRole.Survivor;
            else if (role == 2)
                _roles[senderId] = CharacterRole.Spectator;
            BroadcastPlayerState(senderId);
        }
        bool allReady = AllPlayersReady();
        bool bothRoles = HasBothRoles();
        LogDebug($"[HandleSetRole] AllPlayersReady={allReady}, HasBothRoles={bothRoles}");
        if (allReady && bothRoles)
            SendStartGame();
    }

    void HandleStartGame(ulong senderId, FastBufferReader reader)
    {
        if (!NetworkManager.Singleton.IsServer) return;
        StartGame();
    }

    private void StartGame()
    {
        LogDebug("[StartGame] Starting match...");
        if (lobbyState == LobbyState.Starting) return;
        lobbyState = LobbyState.Starting;

        var selections = new Dictionary<ulong, LobbyPersistentData.PlayerConfig>();
        foreach (var client in NetworkManager.Singleton.ConnectedClientsList)
        {
            ulong cid = client.ClientId;
            int idx = _charIndices.TryGetValue(cid, out int i) ? i : 0;
            bool isKiller = _roles.TryGetValue(cid, out var r) && r == CharacterRole.Killer;
            string charName = "";
            if (isKiller && idx >= 0 && idx < availableKillers.Count)
                charName = availableKillers[idx].characterName;
            else if (!isKiller && idx >= 0 && idx < availableSurvivors.Count)
                charName = availableSurvivors[idx].characterName;
            selections[cid] = new LobbyPersistentData.PlayerConfig
            {
                IsKiller = isKiller,
                CharacterIndex = idx,
                CharacterName = charName
            };
        }
        LobbyPersistentData.Set(selections);

        var writer = new FastBufferWriter(2048, Unity.Collections.Allocator.Temp);
        writer.WriteValueSafe(selections.Count);
        foreach (var kvp in selections)
        {
            writer.WriteValueSafe(kvp.Key);
            writer.WriteValueSafe(kvp.Value.IsKiller);
            writer.WriteValueSafe(kvp.Value.CharacterIndex);
            writer.WriteValueSafe(kvp.Value.CharacterName ?? "");
        }
        foreach (var client in NetworkManager.Singleton.ConnectedClientsList)
        {
            if (client.ClientId == NetworkManager.Singleton.LocalClientId) continue;
            NetworkManager.Singleton.CustomMessagingManager.SendNamedMessage(
                "Lobby_StartBroadcast", client.ClientId, writer, NetworkDelivery.ReliableFragmentedSequenced);
        }

        string map = availableMaps.Length > 0 ? availableMaps[Random.Range(0, availableMaps.Length)] : "TestMap";
        NetworkManager.Singleton.SceneManager.LoadScene(map, LoadSceneMode.Single);
        LogDebug($"[StartGame] Loading map: {map}");
    }

    void BroadcastPlayerState(ulong changedClientId)
    {
        var writer = new FastBufferWriter(1024, Unity.Collections.Allocator.Temp);
        var ids = new List<ulong>(_roles.Keys);
        writer.WriteValueSafe(ids.Count);
        foreach (var id in ids)
        {
            writer.WriteValueSafe(id);
            writer.WriteValueSafe((int)_roles[id]);
            writer.WriteValueSafe(_charIndices.TryGetValue(id, out int ci) ? ci : 0);
            writer.WriteValueSafe(_readyStates.TryGetValue(id, out bool r) && r);
        }

        foreach (var client in NetworkManager.Singleton.ConnectedClientsList)
        {
            if (client.ClientId == NetworkManager.Singleton.LocalClientId) continue;
            NetworkManager.Singleton.CustomMessagingManager.SendNamedMessage(
                MsgStateSync, client.ClientId, writer, NetworkDelivery.ReliableFragmentedSequenced);
        }
    }

    // ── Public API called by LobbyUI ──

    private bool CanSend() =>
        NetworkManager.Singleton != null &&
        NetworkManager.Singleton.CustomMessagingManager != null;

    public void SendToggleReady()
    {
        LogDebug($"[SendToggleReady] Called. IsServer={NetworkManager.Singleton?.IsServer}");
        if (NetworkManager.Singleton != null && NetworkManager.Singleton.IsServer)
        {
            var serverClientId = NetworkManager.Singleton.LocalClientId;
            _readyStates[serverClientId] = !_readyStates.TryGetValue(serverClientId, out bool r) || !r;
            LogDebug($"[SendToggleReady] Server toggled own ready state to {_readyStates[serverClientId]}");
            BroadcastPlayerState(serverClientId);
            bool allReady = AllPlayersReady();
            bool bothRoles = HasBothRoles();
            LogDebug($"[SendToggleReady] AllPlayersReady={allReady}, HasBothRoles={bothRoles}");
            if (allReady && bothRoles)
                SendStartGame();
            return;
        }
        if (!CanSend())
        {
            LogDebug("[SendToggleReady] Cannot send, CanSend() is false");
            return;
        }
        var writer = new FastBufferWriter(4, Unity.Collections.Allocator.Temp);
        NetworkManager.Singleton.CustomMessagingManager.SendNamedMessage(MsgToggleReady,
            NetworkManager.ServerClientId, writer, NetworkDelivery.Reliable);
    }

    public void SendSelectCharacter(int characterIndex)
    {
        if (NetworkManager.Singleton != null && NetworkManager.Singleton.IsServer)
        {
            var serverClientId = NetworkManager.Singleton.LocalClientId;
            _charIndices[serverClientId] = characterIndex;
            BroadcastPlayerState(serverClientId);
            return;
        }
        if (!CanSend()) return;
        var writer = new FastBufferWriter(4, Unity.Collections.Allocator.Temp);
        writer.WriteValueSafe(characterIndex);
        NetworkManager.Singleton.CustomMessagingManager.SendNamedMessage(MsgSelectChar,
            NetworkManager.ServerClientId, writer, NetworkDelivery.Reliable);
    }

    public void SendStartGame()
    {
        if (NetworkManager.Singleton != null && NetworkManager.Singleton.IsServer)
        {
            StartGame();
            return;
        }
        if (!CanSend()) return;
        var writer = new FastBufferWriter(4, Unity.Collections.Allocator.Temp);
        NetworkManager.Singleton.CustomMessagingManager.SendNamedMessage(MsgStartGame,
            NetworkManager.ServerClientId, writer, NetworkDelivery.Reliable);
    }

    public void SetPendingRole(int role) { _pendingRole = role; }

    public void SendSetRole(int role)
    {
        LogDebug($"[SendSetRole] Called with role {role}. IsServer={NetworkManager.Singleton?.IsServer}");
        if (NetworkManager.Singleton != null && NetworkManager.Singleton.IsServer)
        {
            var serverClientId = NetworkManager.Singleton.LocalClientId;
            // 0=Killer, 1=Survivor, 2=Spectator
            if (role == 0 && !_roles.ContainsValue(CharacterRole.Killer))
                _roles[serverClientId] = CharacterRole.Killer;
            else if (role == 1)
                _roles[serverClientId] = CharacterRole.Survivor;
            else if (role == 2)
                _roles[serverClientId] = CharacterRole.Spectator;
            BroadcastPlayerState(serverClientId);

            bool allReady = AllPlayersReady();
            bool bothRoles = HasBothRoles();
            LogDebug($"[SendSetRole] AllPlayersReady={allReady}, HasBothRoles={bothRoles}");
            if (allReady && bothRoles)
                SendStartGame();
            return;
        }
        if (!CanSend())
        {
            LogDebug("[SendSetRole] Cannot send, CanSend() is false");
            return;
        }
        var writer = new FastBufferWriter(4, Unity.Collections.Allocator.Temp);
        writer.WriteValueSafe(role);
        NetworkManager.Singleton.CustomMessagingManager.SendNamedMessage(MsgSetRole,
            NetworkManager.ServerClientId, writer, NetworkDelivery.Reliable);
    }

    // ── Queries ──

    public bool IsKiller(ulong clientId) =>
        _roles.TryGetValue(clientId, out var r) && r == CharacterRole.Killer;

    public bool AllPlayersReady()
    {
        int queuingPlayersCount = 0;
        foreach (var kvp in _readyStates)
        {
            ulong clientId = kvp.Key;
            if (_roles.TryGetValue(clientId, out var role) &&
                (role == CharacterRole.Killer || role == CharacterRole.Survivor))
            {
                if (!kvp.Value)
                {
                    LogDebug($"[AllPlayersReady] Player {clientId} (Role={role}) is NOT ready.");
                    return false;
                }
                queuingPlayersCount++;
            }
        }
        bool result = queuingPlayersCount >= 1;
        LogDebug($"[AllPlayersReady] Result={result} (queuingPlayersCount={queuingPlayersCount})");
        return result;
    }

    public bool HasBothRoles()
    {
        bool hasKiller = false, hasSurvivor = false;
        foreach (var kvp in _roles)
        {
            if (kvp.Value == CharacterRole.Killer) hasKiller = true;
            else if (kvp.Value == CharacterRole.Survivor) hasSurvivor = true;
            LogDebug($"[HasBothRoles] Player {kvp.Key} Role={kvp.Value}");
        }
        bool result = hasKiller && hasSurvivor;
        LogDebug($"[HasBothRoles] Result={result} (hasKiller={hasKiller}, hasSurvivor={hasSurvivor})");
        return result;
    }

    public bool IsReady(ulong clientId) =>
        _readyStates.TryGetValue(clientId, out bool r) && r;

    public int GetCharacterIndex(ulong clientId) =>
        _charIndices.TryGetValue(clientId, out int i) ? i : 0;

    public string GetRoleString(ulong clientId)
    {
        if (_roles.TryGetValue(clientId, out var r))
        {
            if (r == CharacterRole.Killer) return "KILLER";
            if (r == CharacterRole.Spectator) return "SPECTATOR";
            return "SURVIVOR";
        }
        return "SPECTATOR";
    }

    public int GetPlayerCount() =>
        NetworkManager.Singleton?.ConnectedClientsIds.Count ?? 0;

    private static void LogDebug(string msg)
    {
        Debug.Log(msg);
        try
        {
            System.IO.File.AppendAllText("lobby_debug.txt", $"[{System.DateTime.Now:HH:mm:ss}] {msg}\n");
        }
        catch {}
    }
}
