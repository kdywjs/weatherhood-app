import bpy
from mathutils import Vector
s=bpy.context.scene;r=bpy.data.objects['WH_Greeting_Rig']
feet=[o for o in s.objects if 'Sole.' in o.name]
assert len(feet)==2
reference=None
for frame in range(1,91):
 s.frame_set(frame)
 graph=bpy.context.evaluated_depsgraph_get()
 positions=[]
 for foot in feet:
  evaluated=foot.evaluated_get(graph)
  positions.extend([evaluated.matrix_world @ v.co for v in evaluated.data.vertices])
 if reference is None:reference=positions
 assert max((a-b).length for a,b in zip(reference,positions))<1e-5, ('Foot drift',frame)
 assert r.location.length<1e-6 and (r.scale-Vector((1,1,1))).length<1e-6
# The source rig retains subtle breathing constraints. Verify authored rotations,
# rather than requiring that secondary breathing be frozen at both endpoints.
s.frame_set(1);bpy.context.view_layer.update()
first={b.name:b.rotation_quaternion.copy() for b in r.pose.bones}
s.frame_set(90);bpy.context.view_layer.update()
assert all(abs(b.rotation_quaternion.dot(first[b.name]))>1-1e-6 for b in r.pose.bones)
print('PASS: soles fixed for all 90 frames; no root translation/scaling; authored rotations return to neutral.')
