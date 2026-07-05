using Unity.Netcode;
using Unity.Netcode.Components;
using UnityEngine;
using UnityEngine.InputSystem;

/// <summary>
/// DBD-accurate survivor controls:
///   WASD              — move
///   Left Shift        — sprint (only when healthy)
///   C                 — crouch toggle
///   Mouse             — look (third person)
///   Space / E (hold)  — repair generator / open exit gate
///   Space             — struggle on hook (2nd stage)
///   E (tap)           — unhook nearby teammate
///   F (hold)          — self-heal (when injured, near a medkit — or teammate heals you)
///   F (hold)          — heal nearby injured teammate (when healthy)
/// </summary>
[RequireComponent(typeof(CharacterController), typeof(NetworkObject))]
public class SurvivorController : NetworkBehaviour
{
    [Header("Movement")]
    public float walkSpeed   = 4f;
    public float sprintSpeed = 6f;
    public float crouchSpeed = 2f;
    public float gravity     = -20f;

    [Header("Interaction Times (seconds)")]
    public float repairTime  = 80f;  // handled by GeneratorController, this is just FYI
    public float unhookTime  = 2.5f;
    public float healTime    = 16f;

    // ── Network State (readable by animator on all clients) ──
    public NetworkVariable<SurvivorState> state = new NetworkVariable<SurvivorState>(
        SurvivorState.Alive, NetworkVariableReadPermission.Everyone, NetworkVariableWritePermission.Server);

    public NetworkVariable<float> injuryLevel = new NetworkVariable<float>(
        0f, NetworkVariableReadPermission.Everyone, NetworkVariableWritePermission.Server);

    public NetworkVariable<bool> isRepairing = new NetworkVariable<bool>(
        false, NetworkVariableReadPermission.Everyone, NetworkVariableWritePermission.Server);

    public NetworkVariable<bool> isUnhooking = new NetworkVariable<bool>(
        false, NetworkVariableReadPermission.Everyone, NetworkVariableWritePermission.Server);

    public NetworkVariable<bool> isHealing = new NetworkVariable<bool>(
        false, NetworkVariableReadPermission.Everyone, NetworkVariableWritePermission.Server);

    public NetworkVariable<bool> isCrouching = new NetworkVariable<bool>(
        false, NetworkVariableReadPermission.Everyone, NetworkVariableWritePermission.Server);

    public NetworkVariable<bool> isBeingCarried = new NetworkVariable<bool>(
        false, NetworkVariableReadPermission.Everyone, NetworkVariableWritePermission.Server);

    public NetworkVariable<Vector3> networkVelocity = new NetworkVariable<Vector3>(
        Vector3.zero, NetworkVariableReadPermission.Everyone, NetworkVariableWritePermission.Owner);

    public enum SurvivorState { Alive, Injured, Dying, Hooked, Dead, Escaped }

    // ── Components ──
    private CharacterController cc;
    private Vector3 velocity;
    private Camera cam;
    private Keyboard keyboard;
    private Mouse mouse;

    // ── Nearby interactables (owner only) ──
    private GeneratorController nearbyGen;
    private SurvivorController  nearbyHookedSurvivor;
    private SurvivorController  nearbyInjuredSurvivor;
    private ExitGate            nearbyExitGate;

    // ── Interaction state ──
    private bool positionLocked;
    private Vector3 lockedPos;
    private Quaternion lockedRot;
    private bool _wasRepairingLastFrame;
    private bool _wasOpeningGateLastFrame;
    private Coroutine unhookCoroutine;
    private Coroutine healCoroutine;

    // ── Ground snap ──
    [Header("Ground Snap")]
    [Tooltip("How far to raycast down for ground snapping on first frame")]
    public float groundSnapDistance = 2f;
    private bool _groundSnapped;

    // ── Carried camera ──
    [Header("Carried Camera")]
    [Tooltip("Camera offset from survivor when being carried (killer-shoulder view)")]
    public Vector3 carriedCameraOffset = new Vector3(0f, 0.6f, -0.5f);
    private bool _carriedCamera;
    private CameraController _camCtrl;
    private bool _camCtrlWasEnabled;

    void Awake() => cc = GetComponent<CharacterController>();

    public override void OnNetworkSpawn()
    {
        // Snap to ground on first frame (fixes client falling through floor)
        if (IsOwner && cc != null)
            _groundSnapped = false;

        if (IsOwner)
        {
            cam      = Camera.main;
            keyboard = Keyboard.current;
            mouse    = Mouse.current;
        }

        state.OnValueChanged       += OnStateChanged;
        isRepairing.OnValueChanged += (p, n) => { if (!n) UnlockPosition(); };
        isUnhooking.OnValueChanged += (p, n) => { if (!n) UnlockPosition(); };
        isHealing.OnValueChanged   += (p, n) => { if (!n) UnlockPosition(); };
        isBeingCarried.OnValueChanged += OnBeingCarriedChanged;
    }

    public override void OnNetworkDespawn()
    {
        state.OnValueChanged -= OnStateChanged;
    }

    void OnStateChanged(SurvivorState prev, SurvivorState next)
    {
        if (cc != null)
            cc.enabled = next != SurvivorState.Hooked && next != SurvivorState.Dead;

        // If hit mid-interaction, cancel everything
        if (next == SurvivorState.Injured || next == SurvivorState.Dying)
        {
            if (IsOwner) CancelAllInteractionsOwner();
        }
    }

    void Update()
    {
        if (!IsOwner) return;

        if (keyboard == null) keyboard = Keyboard.current;
        if (mouse    == null) mouse    = Mouse.current;
        if (keyboard == null || mouse == null) return;

        if (_carriedCamera) return; // no manual movement while carried

        switch (state.Value)
        {
            case SurvivorState.Alive:
            case SurvivorState.Injured:
                HandleMovement();
                HandleInteractions();
                break;
            case SurvivorState.Hooked:
                HandleHookStruggle();
                break;
            case SurvivorState.Dying:
                HandleCrawling();
                break;
        }

        if (cc != null && cc.enabled)
            networkVelocity.Value = new Vector3(cc.velocity.x, 0f, cc.velocity.z);
    }

    void LateUpdate()
    {
        if (!IsOwner || !_carriedCamera || cam == null) return;

        // Position camera relative to survivor (who is on killer's shoulder)
        cam.transform.position = transform.position
            + transform.right * carriedCameraOffset.x
            + transform.up * carriedCameraOffset.y
            + transform.forward * carriedCameraOffset.z;
        cam.transform.LookAt(transform.position + Vector3.up * 0.5f);
    }

    void OnBeingCarriedChanged(bool prev, bool next)
    {
        if (!IsOwner) return;
        if (cam == null) cam = Camera.main;
        if (cam == null) return;

        if (next)
        {
            _camCtrl = cam.GetComponent<CameraController>();
            if (_camCtrl != null)
            {
                _camCtrlWasEnabled = _camCtrl.enabled;
                _camCtrl.enabled = false;
            }
            _carriedCamera = true;
        }
        else
        {
            _carriedCamera = false;
            if (_camCtrl != null)
                _camCtrl.enabled = _camCtrlWasEnabled;
        }
    }

    // ────────────────────────────────────────────────────
    // Movement
    // ────────────────────────────────────────────────────

    void HandleMovement()
    {
        if (positionLocked)
        {
            // Hold position during interactions — let go releases
            transform.position = lockedPos;
            transform.rotation = lockedRot;
            return;
        }

        float x = 0f, z = 0f;
        if (keyboard.aKey.isPressed || keyboard.leftArrowKey.isPressed)  x = -1f;
        if (keyboard.dKey.isPressed || keyboard.rightArrowKey.isPressed) x =  1f;
        if (keyboard.sKey.isPressed || keyboard.downArrowKey.isPressed)  z = -1f;
        if (keyboard.wKey.isPressed || keyboard.upArrowKey.isPressed)    z =  1f;

        bool sprint = keyboard.leftShiftKey.isPressed && state.Value == SurvivorState.Alive;
        bool crouch = keyboard.cKey.isPressed;

        if (crouch != isCrouching.Value) SetCrouchServerRpc(crouch);

        float speed = crouch ? crouchSpeed : sprint ? sprintSpeed : walkSpeed;
        if (state.Value == SurvivorState.Injured) speed *= 0.85f;

        Vector3 move = Vector3.ClampMagnitude(transform.right * x + transform.forward * z, 1f);

        if (!_groundSnapped)
        {
            _groundSnapped = true;
            Vector3 rayOrigin = transform.position + Vector3.up * cc.height;
            if (Physics.Raycast(rayOrigin, Vector3.down,
                out var snapHit, groundSnapDistance + cc.height, -1, QueryTriggerInteraction.Ignore))
            {
                float bottomY = cc.transform.position.y - cc.height * 0.5f + cc.skinWidth;
                if (snapHit.point.y > bottomY)
                    cc.Move(Vector3.down * (snapHit.point.y - bottomY));
                velocity.y = -2f;
            }
        }

        if (cc.isGrounded && velocity.y < 0f) velocity.y = -2f;
        velocity.y += gravity * Time.deltaTime;
        cc.Move((move * speed + velocity) * Time.deltaTime);

        if (cam != null)
            transform.rotation = Quaternion.Euler(0f, cam.transform.eulerAngles.y, 0f);
    }

    void HandleCrawling()
    {
        float x = 0f, z = 0f;
        if (keyboard.aKey.isPressed) x = -1f;
        if (keyboard.dKey.isPressed) x =  1f;
        if (keyboard.sKey.isPressed) z = -1f;
        if (keyboard.wKey.isPressed) z =  1f;

        Vector3 move = Vector3.ClampMagnitude(transform.right * x + transform.forward * z, 1f);
        if (cc.isGrounded && velocity.y < 0f) velocity.y = -2f;
        velocity.y += gravity * Time.deltaTime;
        cc.Move((move * 1.2f + velocity) * Time.deltaTime);

        if (cam != null)
            transform.rotation = Quaternion.Euler(0f, cam.transform.eulerAngles.y, 0f);
    }

    // ────────────────────────────────────────────────────
    // Interactions
    // ────────────────────────────────────────────────────

    void HandleInteractions()
    {
        bool holdSpace = keyboard.spaceKey.isPressed;
        bool holdE     = keyboard.eKey.isPressed;
        bool tapE      = keyboard.eKey.wasPressedThisFrame;
        bool holdF     = keyboard.fKey.isPressed;
        bool relSpace  = keyboard.spaceKey.wasReleasedThisFrame;
        bool relE      = keyboard.eKey.wasReleasedThisFrame;
        bool relF      = keyboard.fKey.wasReleasedThisFrame;

        // ── Repair Generator: hold Space or E ──
        bool wantsRepair = (holdSpace || holdE) && nearbyGen != null
                           && !nearbyGen.isRepaired.Value && !nearbyGen.isBlocked.Value;
        bool stopRepair  = (relSpace || relE) && _wasRepairingLastFrame;

        if (wantsRepair && !_wasRepairingLastFrame)
        {
            _wasRepairingLastFrame = true;
            LockToTarget(nearbyGen.transform);
            BeginRepairServerRpc(nearbyGen.NetworkObject.NetworkObjectId);
        }
        else if (stopRepair)
        {
            _wasRepairingLastFrame = false;
            EndRepairServerRpc(nearbyGen != null ? nearbyGen.NetworkObject.NetworkObjectId : 0);
            UnlockPosition();
        }

        // ── Unhook Teammate: tap E near hooked survivor ──
        if (tapE && nearbyHookedSurvivor != null && !isUnhooking.Value)
        {
            LockToTarget(nearbyHookedSurvivor.transform);
            BeginUnhookServerRpc(nearbyHookedSurvivor.NetworkObject.NetworkObjectId);
        }

        // ── Heal / Be Healed: hold F ──
        // Healthy survivor near injured = heal them
        if (holdF && !isHealing.Value)
        {
            if (state.Value == SurvivorState.Alive && nearbyInjuredSurvivor != null)
            {
                LockToTarget(nearbyInjuredSurvivor.transform);
                BeginHealServerRpc(nearbyInjuredSurvivor.NetworkObject.NetworkObjectId);
            }
        }
        if (relF && isHealing.Value)
        {
            CancelHealServerRpc();
            UnlockPosition();
        }

        // ── Exit Gate: hold Space or E ──
        bool wantsGate = (holdSpace || holdE) && nearbyExitGate != null
                         && GameManager.Instance != null && GameManager.Instance.exitGatesOpen.Value;
        bool stopGate  = (relSpace || relE) && _wasOpeningGateLastFrame;

        if (wantsGate && !_wasOpeningGateLastFrame)
        {
            _wasOpeningGateLastFrame = true;
            nearbyExitGate.StartOpenServerRpc(OwnerClientId);
        }
        else if (stopGate)
        {
            _wasOpeningGateLastFrame = false;
            nearbyExitGate?.StopOpenServerRpc(OwnerClientId);
        }
    }

    void HandleHookStruggle()
    {
        // Space to struggle on 2nd hook
        if (keyboard.spaceKey.wasPressedThisFrame)
            StruggleServerRpc();
    }

    void CancelAllInteractionsOwner()
    {
        _wasRepairingLastFrame   = false;
        _wasOpeningGateLastFrame = false;
        UnlockPosition();
    }

    // ────────────────────────────────────────────────────
    // Position Lock
    // ────────────────────────────────────────────────────

    void LockToTarget(Transform target)
    {
        lockedPos = transform.position;
        Vector3 dir = (target.position - transform.position);
        dir.y = 0f;
        lockedRot = dir != Vector3.zero
            ? Quaternion.LookRotation(dir.normalized)
            : transform.rotation;
        positionLocked = true;
    }

    void UnlockPosition() => positionLocked = false;

    // ────────────────────────────────────────────────────
    // Trigger Detection
    // ────────────────────────────────────────────────────

    void OnTriggerEnter(Collider other)
    {
        if (!IsOwner) return;
        if (other.TryGetComponent<GeneratorController>(out var gen))   nearbyGen = gen;
        if (other.TryGetComponent<ExitGate>(out var gate))            nearbyExitGate = gate;
        if (other.TryGetComponent<SurvivorController>(out var surv) && surv != this)
        {
            if (surv.state.Value == SurvivorState.Hooked)   nearbyHookedSurvivor  = surv;
            if (surv.state.Value == SurvivorState.Injured)  nearbyInjuredSurvivor = surv;
        }
    }

    void OnTriggerExit(Collider other)
    {
        if (!IsOwner) return;
        if (other.TryGetComponent<GeneratorController>(out var gen) && gen == nearbyGen)
        {
            if (_wasRepairingLastFrame) { EndRepairServerRpc(nearbyGen.NetworkObject.NetworkObjectId); UnlockPosition(); _wasRepairingLastFrame = false; }
            nearbyGen = null;
        }
        if (other.TryGetComponent<ExitGate>(out var gate) && gate == nearbyExitGate)
        {
            if (_wasOpeningGateLastFrame) { nearbyExitGate.StopOpenServerRpc(OwnerClientId); _wasOpeningGateLastFrame = false; }
            nearbyExitGate = null;
        }
        if (other.TryGetComponent<SurvivorController>(out var surv))
        {
            if (surv == nearbyHookedSurvivor)  nearbyHookedSurvivor  = null;
            if (surv == nearbyInjuredSurvivor) nearbyInjuredSurvivor = null;
        }
    }

    // ────────────────────────────────────────────────────
    // Server RPCs — Repair
    // ────────────────────────────────────────────────────

    [Rpc(SendTo.Server, InvokePermission = RpcInvokePermission.Everyone)]
    void BeginRepairServerRpc(ulong genNetId)
    {
        if (!NetworkManager.Singleton.SpawnManager.SpawnedObjects.TryGetValue(genNetId, out var netObj)) return;
        netObj.GetComponent<GeneratorController>()?.StartRepairServerRpc(OwnerClientId);
        isRepairing.Value = true;
    }

    [Rpc(SendTo.Server, InvokePermission = RpcInvokePermission.Everyone)]
    void EndRepairServerRpc(ulong genNetId)
    {
        if (genNetId != 0 && NetworkManager.Singleton.SpawnManager.SpawnedObjects.TryGetValue(genNetId, out var netObj))
            netObj.GetComponent<GeneratorController>()?.StopRepairServerRpc(OwnerClientId);
        isRepairing.Value = false;
    }

    // ────────────────────────────────────────────────────
    // Server RPCs — Unhook
    // ────────────────────────────────────────────────────

    [Rpc(SendTo.Server, InvokePermission = RpcInvokePermission.Everyone)]
    void BeginUnhookServerRpc(ulong survivorNetId)
    {
        isUnhooking.Value = true;
        if (unhookCoroutine != null) StopCoroutine(unhookCoroutine);
        unhookCoroutine = StartCoroutine(UnhookRoutine(survivorNetId));
    }

    System.Collections.IEnumerator UnhookRoutine(ulong survivorNetId)
    {
        yield return new WaitForSeconds(unhookTime);
        if (!isUnhooking.Value) yield break;

        if (NetworkManager.Singleton.SpawnManager.SpawnedObjects.TryGetValue(survivorNetId, out var netObj))
        {
            var surv = netObj.GetComponent<SurvivorController>();
            if (surv != null && surv.state.Value == SurvivorState.Hooked)
                surv.UnhookServerRpc();
        }

        isUnhooking.Value = false;
        UnlockClientRpc();
    }

    [ClientRpc]
    void UnlockClientRpc() { if (IsOwner) UnlockPosition(); }

    // ────────────────────────────────────────────────────
    // Server RPCs — Heal
    // ────────────────────────────────────────────────────

    [Rpc(SendTo.Server, InvokePermission = RpcInvokePermission.Everyone)]
    void BeginHealServerRpc(ulong targetNetId)
    {
        isHealing.Value = true;
        if (healCoroutine != null) StopCoroutine(healCoroutine);
        healCoroutine = StartCoroutine(HealRoutine(targetNetId));
    }

    [Rpc(SendTo.Server, InvokePermission = RpcInvokePermission.Everyone)]
    void CancelHealServerRpc()
    {
        if (healCoroutine != null) StopCoroutine(healCoroutine);
        isHealing.Value = false;
    }

    System.Collections.IEnumerator HealRoutine(ulong targetNetId)
    {
        yield return new WaitForSeconds(healTime);
        if (!isHealing.Value) yield break;

        if (NetworkManager.Singleton.SpawnManager.SpawnedObjects.TryGetValue(targetNetId, out var netObj))
        {
            var target = netObj.GetComponent<SurvivorController>();
            if (target != null && target.state.Value == SurvivorState.Injured)
            {
                target.injuryLevel.Value = 0f;
                target.state.Value = SurvivorState.Alive;
            }
        }

        isHealing.Value = false;
        UnlockClientRpc();
    }

    // ────────────────────────────────────────────────────
    // Server RPCs — State
    // ────────────────────────────────────────────────────

    [Rpc(SendTo.Server, InvokePermission = RpcInvokePermission.Everyone)]
    public void HitServerRpc()
    {
        if (state.Value == SurvivorState.Dead || state.Value == SurvivorState.Escaped) return;

        // Cancel all interactions on hit
        isRepairing.Value = false;
        isHealing.Value   = false;
        isUnhooking.Value = false;
        if (unhookCoroutine != null) StopCoroutine(unhookCoroutine);
        if (healCoroutine   != null) StopCoroutine(healCoroutine);

        if (state.Value == SurvivorState.Alive)
        {
            injuryLevel.Value = 1f;
            state.Value = SurvivorState.Injured;
        }
        else if (state.Value == SurvivorState.Injured)
        {
            state.Value = SurvivorState.Dying;
        }

        HitClientRpc();
    }

    [ClientRpc]
    void HitClientRpc() { if (IsOwner) CancelAllInteractionsOwner(); }

    [Rpc(SendTo.Server, InvokePermission = RpcInvokePermission.Everyone)]
    public void HookServerRpc()
    {
        state.Value = SurvivorState.Hooked;
        isBeingCarried.Value = false;
    }

    [Rpc(SendTo.Server, InvokePermission = RpcInvokePermission.Everyone)]
    public void UnhookServerRpc()
    {
        if (state.Value != SurvivorState.Hooked) return;
        injuryLevel.Value = 1f;
        state.Value = SurvivorState.Injured;
        // Re-enable components
        if (TryGetComponent<CharacterController>(out var survivorCC)) survivorCC.enabled = true;
        if (TryGetComponent<NetworkTransform>(out var nt)) nt.enabled = true;
    }

    [Rpc(SendTo.Server, InvokePermission = RpcInvokePermission.Everyone)]
    void StruggleServerRpc()
    {
        if (state.Value != SurvivorState.Hooked) return;
        if (Random.Range(0f, 100f) < 4f)
        {
            injuryLevel.Value = 1f;
            state.Value = SurvivorState.Injured;
            if (TryGetComponent<CharacterController>(out var survivorCC)) survivorCC.enabled = true;
            if (TryGetComponent<NetworkTransform>(out var nt)) nt.enabled = true;
        }
    }

    [Rpc(SendTo.Server, InvokePermission = RpcInvokePermission.Everyone)]
    void SetCrouchServerRpc(bool val) => isCrouching.Value = val;

    public void SetCarried(bool carried)
    {
        if (!IsServer) return;
        isBeingCarried.Value = carried;
    }

    public void OnEscape()
    {
        if (!IsServer) return;
        if (state.Value == SurvivorState.Escaped) return;
        state.Value = SurvivorState.Escaped;
        GameManager.Instance.SurvivorEscaped(OwnerClientId);
    }

    public void OnSacrificed()
    {
        if (!IsServer) return;
        state.Value = SurvivorState.Dead;
        GameManager.Instance.SurvivorDied();
    }
}