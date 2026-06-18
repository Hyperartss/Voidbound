using Unity.Netcode;
using UnityEngine;

/// <summary>
/// Attach to the same GameObject as NetworkManager.
/// Assign killerPrefab, survivorPrefab, spawnPoints in inspector.
/// First client to connect becomes the killer; all subsequent are survivors.
/// </summary>
public class PlayerSpawner : NetworkBehaviour
{
    public static PlayerSpawner Instance { get; private set; }

    [Header("Prefabs")]
    public GameObject killerPrefab;
    public GameObject survivorPrefab;

    [Header("Spawn Points")]
    public Transform killerSpawnPoint;
    public Transform[] survivorSpawnPoints;

    private ulong killerClientId = ulong.MaxValue;
    private int survivorSpawnIndex = 0;

    void Awake()
    {
        if (Instance != null) { Destroy(gameObject); return; }
        Instance = this;
    }

    public override void OnNetworkSpawn()
    {
        if (!IsServer) return;
        NetworkManager.OnClientConnectedCallback += OnClientConnected;
    }

    public override void OnNetworkDespawn()
    {
        if (!IsServer) return;
        NetworkManager.OnClientConnectedCallback -= OnClientConnected;
    }

    void OnClientConnected(ulong clientId)
    {
        bool isKiller = killerClientId == ulong.MaxValue;
        if (isKiller) killerClientId = clientId;

        if (isKiller)
        {
            SpawnKiller(clientId);
        }
        else
        {
            SpawnSurvivor(clientId);
        }
    }

    void SpawnKiller(ulong clientId)
    {
        if (killerPrefab == null)
        {
            Debug.LogError("[PlayerSpawner] killerPrefab is not assigned!");
            return;
        }

        Vector3 pos = killerSpawnPoint != null ? killerSpawnPoint.position : Vector3.zero;
        Quaternion rot = killerSpawnPoint != null ? killerSpawnPoint.rotation : Quaternion.identity;

        var go = Instantiate(killerPrefab, pos, rot);
        var netObj = go.GetComponent<NetworkObject>();
        if (netObj == null)
        {
            Debug.LogError("[PlayerSpawner] killerPrefab has no NetworkObject component!");
            Destroy(go);
            return;
        }

        netObj.SpawnAsPlayerObject(clientId, true);
        Debug.Log($"[PlayerSpawner] Spawned KILLER for client {clientId}");
    }

    void SpawnSurvivor(ulong clientId)
    {
        if (survivorPrefab == null)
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

        var go = Instantiate(survivorPrefab, sp.position, sp.rotation);
        var netObj = go.GetComponent<NetworkObject>();
        if (netObj == null)
        {
            Debug.LogError("[PlayerSpawner] survivorPrefab has no NetworkObject component!");
            Destroy(go);
            return;
        }

        netObj.SpawnAsPlayerObject(clientId, true);

        // Register survivor with GameManager
        if (GameManager.Instance != null)
            GameManager.Instance.RegisterSurvivor();

        Debug.Log($"[PlayerSpawner] Spawned SURVIVOR for client {clientId}");
    }

    public bool IsKiller(ulong clientId) => clientId == killerClientId;
}