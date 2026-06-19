using Unity.Netcode;
using UnityEngine;

/// <summary>
/// Attach to the same GameObject as NetworkManager.
/// Assign killerPrefab, survivorPrefab, spawnPoints in inspector.
/// First client to connect becomes the killer; all subsequent are survivors.
/// Or, if transitioned from Lobby, spawns using the lobby configuration.
/// </summary>
public class PlayerSpawner : NetworkBehaviour
{
    public static PlayerSpawner Instance { get; private set; }

    [Header("Prefabs (Fallbacks)")]
    public GameObject killerPrefab;
    public GameObject survivorPrefab;

    [Header("Character Prefabs")]
    public GameObject[] killerCharacterPrefabs;
    public GameObject[] survivorCharacterPrefabs;

    [Header("Spawn Points")]
    public Transform killerSpawnPoint;
    public Transform[] survivorSpawnPoints;

    private ulong killerClientId = ulong.MaxValue;
    private int survivorSpawnIndex = 0;
    private bool isListeningToConnections = false;

    void Awake()
    {
        if (Instance != null) { Destroy(gameObject); return; }
        Instance = this;
    }

    public override void OnNetworkSpawn()
    {
        if (!IsServer) return;

        if (LobbyPersistentData.HasLobbyData)
        {
            Debug.Log($"[PlayerSpawner] Spawning using lobby data for {NetworkManager.Singleton.ConnectedClientsList.Count} clients.");
            foreach (var client in NetworkManager.Singleton.ConnectedClientsList)
            {
                ulong cid = client.ClientId;
                if (LobbyPersistentData.Selections.TryGetValue(cid, out var config))
                {
                    Debug.Log($"[PlayerSpawner] Client {cid}: killer={config.IsKiller}, charIdx={config.CharacterIndex}");
                    if (config.IsKiller)
                    {
                        killerClientId = cid;
                        SpawnKiller(cid, config.CharacterIndex);
                    }
                    else
                    {
                        SpawnSurvivor(cid, config.CharacterIndex);
                    }
                }
                else
                {
                    Debug.LogWarning($"[PlayerSpawner] No lobby config for client {cid}, spawning survivor.");
                    SpawnSurvivor(cid, 0);
                }
            }
        }
        else
        {
            Debug.Log("[PlayerSpawner] No lobby persistent data found. Falling back to default spawning.");
            NetworkManager.OnClientConnectedCallback += OnClientConnected;
            isListeningToConnections = true;

            // Spawn for any client already connected (like the local Host)
            foreach (var client in NetworkManager.ConnectedClientsList)
            {
                if (client.PlayerObject == null)
                {
                    OnClientConnected(client.ClientId);
                }
            }
        }
    }

    public override void OnNetworkDespawn()
    {
        if (!IsServer) return;
        if (isListeningToConnections && NetworkManager != null)
        {
            NetworkManager.OnClientConnectedCallback -= OnClientConnected;
        }
    }

    void OnClientConnected(ulong clientId)
    {
        bool isKiller = killerClientId == ulong.MaxValue;
        if (isKiller) killerClientId = clientId;

        if (isKiller)
        {
            SpawnKiller(clientId, 0);
        }
        else
        {
            SpawnSurvivor(clientId, 0);
        }
    }

    void SpawnKiller(ulong clientId, int characterIndex)
    {
        GameObject prefab = killerPrefab;
        if (killerCharacterPrefabs != null && characterIndex >= 0 && characterIndex < killerCharacterPrefabs.Length)
        {
            if (killerCharacterPrefabs[characterIndex] != null)
            {
                prefab = killerCharacterPrefabs[characterIndex];
            }
        }

        if (prefab == null)
        {
            Debug.LogError("[PlayerSpawner] killerPrefab is not assigned!");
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
        Debug.Log($"[PlayerSpawner] Spawned KILLER for client {clientId} using prefab '{prefab.name}'");
    }

    void SpawnSurvivor(ulong clientId, int characterIndex)
    {
        GameObject prefab = survivorPrefab;
        if (survivorCharacterPrefabs != null && characterIndex >= 0 && characterIndex < survivorCharacterPrefabs.Length)
        {
            if (survivorCharacterPrefabs[characterIndex] != null)
            {
                prefab = survivorCharacterPrefabs[characterIndex];
            }
        }

        if (prefab == null)
        {
            Debug.LogError("[PlayerSpawner] survivorPrefab is not assigned!");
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

        // Register survivor with GameManager
        if (GameManager.Instance != null)
            GameManager.Instance.RegisterSurvivor();

        Debug.Log($"[PlayerSpawner] Spawned SURVIVOR for client {clientId} using prefab '{prefab.name}'");
    }

    public bool IsKiller(ulong clientId) => clientId == killerClientId;
}