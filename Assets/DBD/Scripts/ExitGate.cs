using Unity.Netcode;
using UnityEngine;

public class ExitGate : NetworkBehaviour
{
    [Header("Settings")]
    public float openTime = 20f;

    [Header("Network State")]
    public NetworkVariable<float> openProgress = new NetworkVariable<float>(
        0f, NetworkVariableReadPermission.Everyone, NetworkVariableWritePermission.Server);

    public NetworkVariable<bool> isOpen = new NetworkVariable<bool>(
        false, NetworkVariableReadPermission.Everyone, NetworkVariableWritePermission.Server);

    public NetworkVariable<bool> isBeingOpened = new NetworkVariable<bool>(
        false, NetworkVariableReadPermission.Everyone, NetworkVariableWritePermission.Server);

    // Track which players are activating
    private ulong activatingPlayerId = ulong.MaxValue;

    // The physical door to move (optional — assign in inspector)
    [Header("Optional")]
    public Transform doorTransform;
    public Vector3 openOffset = new Vector3(0f, 4f, 0f);
    private Vector3 doorClosedPos;
    private Vector3 doorOpenPos;

    public override void OnNetworkSpawn()
    {
        openProgress.OnValueChanged += OnProgressChanged;
        isOpen.OnValueChanged += OnGateOpened;

        if (doorTransform != null)
        {
            doorClosedPos = doorTransform.localPosition;
            doorOpenPos = doorClosedPos + openOffset;
        }
    }

    public override void OnNetworkDespawn()
    {
        openProgress.OnValueChanged -= OnProgressChanged;
        isOpen.OnValueChanged -= OnGateOpened;
    }

    void OnProgressChanged(float prev, float next)
    {
        // Move door proportionally to progress (0–100)
        if (doorTransform != null && !isOpen.Value)
        {
            float t = next / 100f;
            doorTransform.localPosition = Vector3.Lerp(doorClosedPos, doorOpenPos, t);
        }
    }

    void OnGateOpened(bool prev, bool next)
    {
        if (next)
        {
            Debug.Log($"[ExitGate] {gameObject.name} is OPEN!");
            if (doorTransform != null)
                doorTransform.localPosition = doorOpenPos;
            // TODO: Play gate open sound / VFX
        }
    }

    void Update()
    {
        if (!IsServer) return;
        if (isOpen.Value) return;

        // Gate can only be opened once generators are repaired
        if (GameManager.Instance == null || !GameManager.Instance.exitGatesOpen.Value) return;

        if (activatingPlayerId == ulong.MaxValue) return;

        float gain = (100f / openTime) * Time.deltaTime;
        openProgress.Value = Mathf.Min(100f, openProgress.Value + gain);

        if (openProgress.Value >= 100f)
        {
            isOpen.Value = true;
            isBeingOpened.Value = false;
            activatingPlayerId = ulong.MaxValue;
            GateOpenedClientRpc();
        }
    }

    // Called by survivor holding E near gate
    [ServerRpc(RequireOwnership = false)]
    public void StartOpenServerRpc(ulong playerId)
    {
        if (isOpen.Value) return;
        if (GameManager.Instance == null || !GameManager.Instance.exitGatesOpen.Value)
        {
            Debug.Log("[ExitGate] Gates not powered yet — repair all generators first!");
            return;
        }

        activatingPlayerId = playerId;
        isBeingOpened.Value = true;
        Debug.Log($"[ExitGate] Player {playerId} is opening exit gate {gameObject.name}");
    }

    // Called when survivor walks away or releases E
    [ServerRpc(RequireOwnership = false)]
    public void StopOpenServerRpc(ulong playerId)
    {
        if (activatingPlayerId != playerId) return;
        activatingPlayerId = ulong.MaxValue;
        isBeingOpened.Value = false;
        Debug.Log($"[ExitGate] Player {playerId} stopped opening {gameObject.name}");
    }

    // ────────────────────────────────────────────────────
    // Escape Detection
    // ────────────────────────────────────────────────────

    void OnTriggerStay(Collider other)
    {
        if (!IsServer) return;
        if (!isOpen.Value) return;

        if (!other.TryGetComponent<SurvivorController>(out var surv)) return;

        if (surv.state.Value == SurvivorController.SurvivorState.Alive
         || surv.state.Value == SurvivorController.SurvivorState.Injured)
        {
            surv.OnEscape();
        }
    }

    [ClientRpc]
    void GateOpenedClientRpc()
    {
        Debug.Log($"[ExitGate] {gameObject.name} swings open! Run!");
        // TODO: Play gate sound / siren / VFX
    }
}