using UnityEngine;

[CreateAssetMenu(menuName = "Voidbound/Killer", fileName = "NewKiller")]
public class KillerData : CharacterData
{
    [Header("Killer Stats")]
    public float moveSpeed = 5.2f;
    public float carrySpeedMultiplier = 0.75f;
    public float terrorRadius = 32f;
    public float attackRange = 2.5f;
    public float attackAngle = 70f;
    public float attackCooldown = 3f;
    public float hookRange = 3.5f;

    [Header("First Person")]
    public Vector3 cameraPosition = new Vector3(0f, 1.75f, 0.1f);
    public float fieldOfView = 90f;

    [Header("Power")]
    public string powerName;
    [TextArea(2, 5)] public string powerDescription;
    public float powerCooldown;
}
