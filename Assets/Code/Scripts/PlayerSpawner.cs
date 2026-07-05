using System.Collections.Generic;
using Unity.Netcode;
using UnityEngine;

public class PlayerSpawner : NetworkBehaviour
{
    public static PlayerSpawner Instance { get; private set; }

    [Header("Fallback Prefabs")]
    public GameObject killerPrefab;
    public GameObject survivorPrefab;

    [Header("Spawn Points")]
    public Transform killerSpawnPoint;
    public Transform[] survivorSpawnPoints;

    [Header("Spawn Snapping")]
    [Tooltip("If true, sends a ClientRpc after spawn to force the client to the exact spawn position (fixes NetworkTransform drift)")]
    public bool snapClientPosition = true;

    private ulong killerClientId = ulong.MaxValue;
    private int survivorSpawnIndex = 0;
    private bool isListeningToConnections = false;
    private bool hasSpawned = false;

    private Dictionary<string, CharacterData> _charByName;

    void Awake()
    {
        if (Instance != null) { Destroy(gameObject); return; }
        Instance = this;

        LoadCharacterCatalog();
    }

    private void LoadCharacterCatalog()
    {
        _charByName = new Dictionary<string, CharacterData>();
        foreach (var k in Resources.LoadAll<KillerData>("GameData"))
            _charByName[k.characterName] = k;
        foreach (var s in Resources.LoadAll<SurvivorData>("GameData"))
            _charByName[s.characterName] = s;
    }

    public override void OnNetworkSpawn()
    {
        if (!IsServer) return;

        NetworkManager.SceneManager.OnSceneEvent += OnSceneEvent;
    }

    void OnSceneEvent(SceneEvent sceneEvent)
    {
        if (sceneEvent.SceneEventType == SceneEventType.LoadEventCompleted)
        {
            NetworkManager.SceneManager.OnSceneEvent -= OnSceneEvent;
            SpawnAllPlayers();
        }
    }

    void SpawnAllPlayers()
    {
        if (hasSpawned) return;
        hasSpawned = true;

        if (LobbyPersistentData.HasLobbyData)
        {
            Debug.Log($"[PlayerSpawner] Spawning using lobby data for {NetworkManager.ConnectedClientsList.Count} clients.");
            foreach (var client in NetworkManager.ConnectedClientsList)
            {
                ulong cid = client.ClientId;
                if (LobbyPersistentData.Selections.TryGetValue(cid, out var config))
                {
                    Debug.Log($"[PlayerSpawner] Client {cid}: killer={config.IsKiller}, char='{config.CharacterName}'");
                    if (config.IsKiller)
                    {
                        killerClientId = cid;
                        SpawnKiller(cid, config.CharacterName);
                    }
                    else
                    {
                        SpawnSurvivor(cid, config.CharacterName);
                    }
                }
                else
                {
                    Debug.LogWarning($"[PlayerSpawner] No lobby config for client {cid}, spawning survivor.");
                    SpawnSurvivor(cid, "");
                }
            }
        }
        else
        {
            Debug.Log("[PlayerSpawner] No lobby persistent data found. Falling back to default spawning.");
            NetworkManager.OnClientConnectedCallback += OnClientConnected;
            isListeningToConnections = true;

            foreach (var client in NetworkManager.ConnectedClientsList)
            {
                if (client.PlayerObject == null)
                    OnClientConnected(client.ClientId);
            }
        }
    }

    public override void OnNetworkDespawn()
    {
        if (!IsServer) return;
        NetworkManager.SceneManager.OnSceneEvent -= OnSceneEvent;
        if (isListeningToConnections && NetworkManager != null)
            NetworkManager.OnClientConnectedCallback -= OnClientConnected;
    }

    void OnClientConnected(ulong clientId)
    {
        bool isKiller = killerClientId == ulong.MaxValue;
        if (isKiller) killerClientId = clientId;

        if (isKiller)
            SpawnKiller(clientId, "");
        else
            SpawnSurvivor(clientId, "");
    }

    private GameObject ResolvePrefab(string characterName, bool isKiller)
    {
        if (!string.IsNullOrEmpty(characterName) &&
            _charByName.TryGetValue(characterName, out var cd) &&
            cd.characterPrefab != null)
            return cd.characterPrefab;

        return isKiller ? killerPrefab : survivorPrefab;
    }

    void SpawnKiller(ulong clientId, string characterName)
    {
        GameObject prefab = ResolvePrefab(characterName, true);

        if (prefab == null)
        {
            Debug.LogError("[PlayerSpawner] No killer prefab available!");
            return;
        }

        Vector3 pos = killerSpawnPoint != null ? killerSpawnPoint.position : Vector3.zero;
        Quaternion rot = killerSpawnPoint != null ? killerSpawnPoint.rotation : Quaternion.identity;

        var go = Instantiate(prefab, pos, rot);
        var netObj = go.GetComponent<NetworkObject>();
        if (netObj == null)
        {
            Debug.LogError($"[PlayerSpawner] Killer prefab '{prefab.name}' has no NetworkObject component!");
            Destroy(go);
            return;
        }

        netObj.SpawnAsPlayerObject(clientId, true);
        if (snapClientPosition)
            SnapPlayerPositionClientRpc(netObj.NetworkObjectId, pos, rot, new ClientRpcParams { Send = new ClientRpcSendParams { TargetClientIds = new[] { clientId } } });
        Debug.Log($"[PlayerSpawner] Spawned KILLER for client {clientId} using prefab '{prefab.name}'");
    }

    void SpawnSurvivor(ulong clientId, string characterName)
    {
        GameObject prefab = ResolvePrefab(characterName, false);

        if (prefab == null)
        {
            Debug.LogError("[PlayerSpawner] No survivor prefab available!");
            return;
        }

        if (survivorSpawnPoints == null || survivorSpawnPoints.Length == 0)
        {
            Debug.LogError("[PlayerSpawner] No survivor spawn points assigned!");
            return;
        }

        Transform sp = survivorSpawnPoints[survivorSpawnIndex % survivorSpawnPoints.Length];
        survivorSpawnIndex++;

        var go = Instantiate(prefab, sp.position, sp.rotation);
        var netObj = go.GetComponent<NetworkObject>();
        if (netObj == null)
        {
            Debug.LogError($"[PlayerSpawner] Survivor prefab '{prefab.name}' has no NetworkObject component!");
            Destroy(go);
            return;
        }

        netObj.SpawnAsPlayerObject(clientId, true);
        if (snapClientPosition)
            SnapPlayerPositionClientRpc(netObj.NetworkObjectId, sp.position, sp.rotation, new ClientRpcParams { Send = new ClientRpcSendParams { TargetClientIds = new[] { clientId } } });

        if (GameManager.Instance != null)
            GameManager.Instance.RegisterSurvivor();

        Debug.Log($"[PlayerSpawner] Spawned SURVIVOR for client {clientId} using prefab '{prefab.name}'");
    }

    [ClientRpc]
    void SnapPlayerPositionClientRpc(ulong netId, Vector3 position, Quaternion rotation, ClientRpcParams rpcParams = default)
    {
        if (NetworkManager.Singleton.SpawnManager.SpawnedObjects.TryGetValue(netId, out var netObj))
        {
            netObj.transform.position = position;
            netObj.transform.rotation = rotation;
            var cc = netObj.GetComponent<CharacterController>();
            if (cc != null)
            {
                cc.enabled = false;
                netObj.transform.position = position;
                cc.enabled = true;
            }
        }
    }

    public bool IsKiller(ulong clientId) => clientId == killerClientId;
}
