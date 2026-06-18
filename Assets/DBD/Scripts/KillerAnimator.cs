using Unity.Netcode;
using Unity.Netcode.Components;
using UnityEngine;

/// <summary>
/// Full killer animation driver. Uses NetworkAnimator for trigger sync.
/// Add NetworkAnimator to the killer prefab and assign it here.
///
/// Required Animator Parameters:
///   Float   Speed          — 0=idle, 1=walking, driven every frame
///   Bool    IsCarrying     — true while holding a survivor
///   Trigger Attack         — melee swing (synced via NetworkAnimator)
///   Trigger PickUp         — picking up downed survivor
///   Trigger HookSurvivor   — hooking onto hook
///   Trigger GenKick        — kicking a generator
/// </summary>
[RequireComponent(typeof(KillerController))]
public class KillerAnimator : NetworkBehaviour
{
    [Header("Components")]
    public Animator animator;
    public NetworkAnimator networkAnimator;

    [Header("Parameter Names — must match your Animator exactly")]
    public string speedParam      = "Speed";
    public string carryParam      = "IsCarrying";
    public string attackTrigger   = "Attack";
    public string pickUpTrigger   = "PickUp";
    public string hookTrigger     = "HookSurvivor";
    public string genKickTrigger  = "GenKick";

    [Header("Speed Smoothing")]
    public float speedSmoothTime = 0.08f;

    private KillerController killer;
    private float smoothSpeed;
    private float speedVelocity;

    void Awake()
    {
        killer = GetComponent<KillerController>();

        if (animator == null)
            animator = GetComponentInChildren<Animator>();

        if (networkAnimator == null)
            networkAnimator = GetComponent<NetworkAnimator>();

        if (animator == null)
            Debug.LogWarning("[KillerAnimator] No Animator found! Assign one.");
        if (networkAnimator == null)
            Debug.LogWarning("[KillerAnimator] No NetworkAnimator! Triggers won't sync to other clients.");
    }

    public override void OnNetworkSpawn()
    {
        // Subscribe to events from KillerController
        killer.isCarrying.OnValueChanged += OnCarryChanged;
        killer.OnAttackSwing += () => FireTrigger(attackTrigger);
        killer.OnPickUp      += () => FireTrigger(pickUpTrigger);
        killer.OnHookAction  += () => FireTrigger(hookTrigger);
        killer.OnGenKick     += () => FireTrigger(genKickTrigger);
    }

    public override void OnNetworkDespawn()
    {
        killer.isCarrying.OnValueChanged -= OnCarryChanged;
        // Events auto-cleanup on destroy
    }

    void Update()
    {
        if (animator == null) return;

        // networkVelocity is owner-written, synced to all — use it for speed on every client
        float speed      = killer.networkVelocity.Value.magnitude;
        float normalized = Mathf.Clamp01(speed / killer.moveSpeed);
        smoothSpeed = Mathf.SmoothDamp(smoothSpeed, normalized, ref speedVelocity, speedSmoothTime);
        SetFloat(speedParam, smoothSpeed);
    }

    void OnCarryChanged(bool prev, bool next)
        => SetBool(carryParam, next);

    // ── Helpers ──

    // Triggers must go through NetworkAnimator to replicate to all clients
    void FireTrigger(string name)
    {
        if (!HasParam(name)) return;

        if (networkAnimator != null && IsOwner)
            networkAnimator.SetTrigger(name);   // owner fires → replicates to all
        else if (networkAnimator == null)
            animator.SetTrigger(name);           // fallback: local only
    }

    void SetFloat(string name, float val)
    {
        if (HasParam(name)) animator.SetFloat(name, val);
    }

    void SetBool(string name, bool val)
    {
        if (HasParam(name)) animator.SetBool(name, val);
    }

    bool HasParam(string name)
    {
        if (animator == null) return false;
        foreach (var p in animator.parameters)
            if (p.name == name) return true;
        return false;
    }
}