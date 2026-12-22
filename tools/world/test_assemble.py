import copy
import tempfile
import unittest
from pathlib import Path
from assemble import assemble, sha

class AssemblyTests(unittest.TestCase):
    def setUp(self):
        self.temp=tempfile.TemporaryDirectory()
        self.root=Path(self.temp.name)
        target=self.root/"assets/world"
        target.mkdir(parents=True)
        self.spec={"version":1,"require_all_carla_towns":False,"regions":[],"links":[]}
        for i in range(2):
            scene=target/f"map{i}.tscn"
            mesh=target/f"mesh{i}.glb"
            # Test bytes only; the engine's collider/scene test is separate.
            scene.write_text("[gd_scene] # fixture")
            mesh.write_bytes(bytes([i]))
            self.spec["regions"].append({
                "id":f"Town{i+1:02d}", "offset":[i*100,0,0], "yaw_deg":0,
                "license":"CC-BY", "source_url":"https://example.invalid/test", "credit":"synthetic test",
                "reviewed":True,
                "tiles":[{"id":"0","scene":f"res://assets/world/map{i}.tscn","origin":[0,0,0],
                          "bounds":[0,-50,100,50],"sha256":sha(scene),
                          "dependencies":{f"res://assets/world/mesh{i}.glb":sha(mesh)}}],
                "roads":[[[0,0,0],[100,0,0]]],"landmarks":[{"name":f"Town{i+1}","position":[50,0,0]}]})
        self.spec["links"]=[{"a":"Town01","b":"Town02","road_a":0,"road_b":0,"end_a":"end","end_b":"start"}]

    def tearDown(self):
        self.temp.cleanup()

    def test_merge(self):
        pack=assemble(self.spec,self.root)
        self.assertEqual(len(pack["tiles"]),2)
        self.assertEqual(pack["tiles"][1]["origin"],[100,0,0])
        self.assertEqual(pack["landmarks"][1]["position"],[150,0,0])
        self.assertEqual(pack["roads"][0]["points"][-1],pack["roads"][1]["points"][0])

    def test_gap_rejected(self):
        spec=copy.deepcopy(self.spec); spec["regions"][1]["offset"][0]+=3
        with self.assertRaisesRegex(ValueError,"unconnected road ends"):
            assemble(spec,self.root)

    def test_disconnected_rejected(self):
        spec=copy.deepcopy(self.spec); spec["links"]=[]
        with self.assertRaisesRegex(ValueError,"disconnected"):
            assemble(spec,self.root)

    def test_missing_towns_rejected(self):
        spec=copy.deepcopy(self.spec); spec["require_all_carla_towns"]=True
        with self.assertRaisesRegex(ValueError,"missing requested"):
            assemble(spec,self.root)

    def test_dependency_changed(self):
        (self.root/"assets/world/mesh0.glb").write_bytes(b"changed")
        with self.assertRaisesRegex(ValueError,"changed dependency"):
            assemble(self.spec,self.root)

    def test_review_required(self):
        spec=copy.deepcopy(self.spec); spec["regions"][0]["reviewed"]=False
        with self.assertRaisesRegex(ValueError,"rights review"):
            assemble(spec,self.root)

if __name__=="__main__":
    unittest.main()
