using Unity.Netcode;
using UnityEngine;

public class HookController : NetworkBehaviour
{
    [Header("Settings")]
    public float firstHookDuration  = 60f;
    public float autoSacrificeRate  = 4f;
    public float struggleEscapeChance = 4f;

    [Header("Hook Mount Point")]
    [Tooltip("Where the survivor is placed when hooked. Set this to a child transform above the hook.")]
    public Transform mountPoint;
    [Tooltip("Offset from mount point so the survivor's chest aligns with the hook. Negative Y = down.")]
    public Vector3 mountOffset = new Vector3(0f, -1.2f, 0f);

    [Header("Network State")]
    public NetworkVariable<bool> isOccupied = new NetworkVariable<bool>(
        false, NetworkVariableReadPermission.Everyone, NetworkVariableWritePermission.Server);

    public NetworkVariable<ulong> hookedSurvivorId = new NetworkVariable<ulong>(
        ulong.MaxValue, NetworkVariableReadPermission.Everyone, NetworkVariableWritePermission.Server);

    public NetworkVariable<HookStage> stage = new NetworkVariable<HookStage>(
        HookStage.Empty, NetworkVariableReadPermission.Everyone, NetworkVariableWritePermission.Server);

    public NetworkVariable<float> sacrificeProgress = new NetworkVariable<float>(
        0f, NetworkVariableReadPermission.Everyone, NetworkVariableWritePermission.Server);

    public enum HookStage { Empty, FirstHook, SecondHook, Sacrificed }

    private int hookCount = 0;
    private SurvivorController hookedSurvivor;
    private float firstHookTimer;

    public override void OnNetworkSpawn()
    {
        if (IsServer && GameManager.Instance != null)
            GameManager.Instance.RegisterHook(this);

        // Auto-create mount point if not assigned
        if (mountPoint == null)
        {
            var mp = new GameObject("MountPoint");
            mp.transform.SetParent(transform);
            mp.transform.localPosition = new Vector3(0f, 2.2f, 0f); // above hook
            mountPoint = mp.transform;
        }

        stage.OnValueChanged      += (p, n) => Debug.Log($"[Hook] {gameObject.name}: {p} -> {n}");
        hookedSurvivorId.OnValueChanged += OnHookedSurvivorChanged;
    }

    public override void OnNetworkDespawn()
    {
        stage.OnValueChanged            -= (p, n) => Debug.Log($"[Hook] {gameObject.name}: {p} -> {n}");
        hookedSurvivorId.OnValueChanged -= OnHookedSurvivorChanged;
    }

    // When hookedSurvivorId changes on clients, snap the survivor to the mount point
    void OnHookedSurvivorChanged(ulong prev, ulong next)
    {
        if (next == ulong.MaxValue) return;

        if (NetworkManager.Singleton.SpawnManager.SpawnedObjects.TryGetValue(next, out var netObj))
        {
            // Snap on all clients
            netObj.transform.position = mountPoint.position + mountOffset;
            netObj.transform.rotation = mountPoint.rotation;
        }
    }

    void Update()
    {
        if (!IsServer || !isOccupied.Value || hookedSurvivor == null) return;

        // Keep survivor pinned to mount point every frame
        hookedSurvivor.transform.position = mountPoint.position + mountOffset;
        hookedSurvivor.transform.rotation = mountPoint.rotation;

        switch (stage.Value)
        {
            case HookStage.FirstHook:
                firstHookTimer -= Time.deltaTime;
                if (firstHookTimer <= 0f) AdvanceToSecondHook();
                break;

            case HookStage.SecondHook:
                sacrificeProgress.Value += autoSacrificeRate * Time.deltaTime;
                if (sacrificeProgress.Value >= 100f) SacrificeSurvivor();
                break;
        }
    }

    // ────────────────────────────────────────────────────
    // Hook a Survivor
    // ────────────────────────────────────────────────────

    [Rpc(SendTo.Server, InvokePermission = RpcInvokePermission.Everyone)]
    public void HookSurvivorServerRpc(ulong survivorNetId)
    {
        if (isOccupied.Value) { Debug.LogWarning("[Hook] Already occupied."); return; }

        if (!NetworkManager.Singleton.SpawnManager.SpawnedObjects.TryGetValue(survivorNetId, out var netObj))
        {
            Debug.LogWarning($"[Hook] Could not find survivor {survivorNetId}");
            return;
        }

        hookedSurvivor = netObj.GetComponent<SurvivorController>();
        if (hookedSurvivor == null) { Debug.LogWarning("[Hook] No SurvivorController."); return; }

        // Disable CharacterController so we can freely position the survivor
        if (netObj.TryGetComponent<CharacterController>(out var survivorCC))
            survivorCC.enabled = false;

        // Disable NetworkTransform so the hook owns position, not the client
        if (netObj.TryGetComponent<Unity.Netcode.Components.NetworkTransform>(out var nt))
            nt.enabled = false;

        hookedSurvivorId.Value = survivorNetId;
        isOccupied.Value = true;
        hookCount++;

        hookedSurvivor.HookServerRpc();

        // Snap immediately on server
        netObj.transform.position = mountPoint.position + mountOffset;
        netObj.transform.rotation = mountPoint.rotation;

        if (hookCount == 1)
        {
            stage.Value = HookStage.FirstHook;
            sacrificeProgress.Value = 0f;
            firstHookTimer = firstHookDuration;
        }
        else
        {
            AdvanceToSecondHook();
        }

        HookSurvivorClientRpc(survivorNetId, stage.Value);
    }

    void AdvanceToSecondHook()
    {
        stage.Value = HookStage.SecondHook;
        sacrificeProgress.Value = 0f;
        SecondHookClientRpc(hookedSurvivorId.Value);
    }

    // ────────────────────────────────────────────────────
    // Unhook (by teammate)
    // ────────────────────────────────────────────────────

    [Rpc(SendTo.Server, InvokePermission = RpcInvokePermission.Everyone)]
    public void UnhookSurvivorServerRpc()
    {
        if (!isOccupied.Value || hookedSurvivor == null) return;

        // Re-enable movement components
        RestoreSurvivorComponents(hookedSurvivor.NetworkObject);

        hookedSurvivor.UnhookServerRpc();
        ReleaseHook();
        UnhookClientRpc();
    }

    // ────────────────────────────────────────────────────
    // Struggle
    // ────────────────────────────────────────────────────

    [Rpc(SendTo.Server, InvokePermission = RpcInvokePermission.Everyone)]
    public void StruggleServerRpc()
    {
        if (stage.Value != HookStage.SecondHook || !isOccupied.Value || hookedSurvivor == null) return;

        float roll = Random.Range(0f, 100f);
        if (roll < struggleEscapeChance)
        {
            RestoreSurvivorComponents(hookedSurvivor.NetworkObject);
            hookedSurvivor.UnhookServerRpc();
            ReleaseHook();
            StruggleEscapeClientRpc();
        }
    }

    // ────────────────────────────────────────────────────
    // Sacrifice
    // ────────────────────────────────────────────────────

    void SacrificeSurvivor()
    {
        if (hookedSurvivor == null) return;

        stage.Value = HookStage.Sacrificed;
        hookedSurvivor.OnSacrificed();
        SacrificeClientRpc(hookedSurvivorId.Value);

        hookedSurvivor = null;
        hookedSurvivorId.Value = ulong.MaxValue;
        isOccupied.Value = false;
        sacrificeProgress.Value = 0f;
    }

    void ReleaseHook()
    {
        isOccupied.Value = false;
        hookedSurvivorId.Value = ulong.MaxValue;
        sacrificeProgress.Value = 0f;
        stage.Value = HookStage.Empty;
        hookedSurvivor = null;
    }

    void RestoreSurvivorComponents(NetworkObject netObj)
    {
        if (netObj == null) return;

        if (netObj.TryGetComponent<CharacterController>(out var cc))
            cc.enabled = true;

        if (netObj.TryGetComponent<Unity.Netcode.Components.NetworkTransform>(out var nt))
            nt.enabled = true;
    }

    // ────────────────────────────────────────────────────
    // Client RPCs
    // ────────────────────────────────────────────────────

    [ClientRpc]
    void HookSurvivorClientRpc(ulong id, HookStage hookStage)
    {
        Debug.Log($"[Hook] Survivor {id} hooked — stage {hookStage}");
        // Snap position on all clients too
        if (NetworkManager.Singleton.SpawnManager.SpawnedObjects.TryGetValue(id, out var netObj))
        {
            netObj.transform.position = mountPoint.position + mountOffset;
            netObj.transform.rotation = mountPoint.rotation;
        }
    }

    [ClientRpc]
    void SecondHookClientRpc(ulong id) => Debug.Log($"[Hook] Survivor {id} on SECOND hook!");

    [ClientRpc]
    void SacrificeClientRpc(ulong id)  => Debug.Log($"[Hook] Survivor {id} sacrificed!");

    [ClientRpc]
    void UnhookClientRpc()             => Debug.Log("[Hook] Survivor unhooked by teammate!");

    [ClientRpc]
    void StruggleEscapeClientRpc()     => Debug.Log("[Hook] Survivor escaped by struggling!");
}