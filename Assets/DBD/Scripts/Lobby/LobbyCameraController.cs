using UnityEngine;

public class LobbyCameraController : MonoBehaviour
{
    public float moveSpeed = 3f;
    public float rotateSpeed = 3f;

    [Header("Scene Transforms (assigned at runtime)")]
    public Transform targetBase;
    public Transform targetShop;
    public Transform targetInventory;

    private Camera _cam;
    private Vector3 _targetPos;
    private Quaternion _targetRot;
    private bool _hasTarget;

    void Start()
    {
        _cam = GetComponent<Camera>();
        var t = _cam.transform;
        _targetPos = t.position;
        _targetRot = t.rotation;
        _hasTarget = true;
    }

    void Update()
    {
        if (!_hasTarget) return;
        _cam.transform.position = Vector3.Lerp(_cam.transform.position, _targetPos, Time.deltaTime * moveSpeed);
        _cam.transform.rotation = Quaternion.Lerp(_cam.transform.rotation, _targetRot, Time.deltaTime * rotateSpeed);
    }

    public void MoveTo(Vector3 position, Quaternion rotation)
    {
        _targetPos = position;
        _targetRot = rotation;
        _hasTarget = true;
    }

    public void MoveToBase() { MoveToTarget(targetBase); }
    public void MoveToShop() { MoveToTarget(targetShop); }
    public void MoveToInventory() { MoveToTarget(targetInventory); }

    private void MoveToTarget(Transform t)
    {
        if (t == null) return;
        MoveTo(t.position, t.rotation);
    }
}
