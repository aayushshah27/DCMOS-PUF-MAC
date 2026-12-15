import importlib.util,pathlib,unittest
p=pathlib.Path(__file__).resolve().parents[1]/'scripts'/'analyze.py'
spec=importlib.util.spec_from_file_location('metrics',p);m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
def row(board,trial,response,condition='nominal',challenge=0,build='same'):
    return dict(board_id=board,architecture='CRO',build_id=build,condition=condition,
                trial=str(trial),challenge=str(challenge),response=str(response),valid_mask='255',
                overflow_mask='0',source='hardware')
class Metrics(unittest.TestCase):
    def test_exact_hd(self):
        rr=[row('A',0,0),row('A',1,1),row('B',0,15),row('B',1,15)]
        out=m.analyze(rr)[0]
        self.assertEqual(out['uniqueness_percent'],50)
        self.assertEqual(out['reliability_percent'],93.75)
    def test_one_chip_not_unique(self):
        self.assertIsNone(m.analyze([row('A',0,0),row('A',1,255)])[0]['uniqueness_percent'])
    def test_builds_separated(self):
        out=m.analyze([row('A',0,0,build='a'),row('B',0,255,build='b')])
        self.assertTrue(all(x['uniqueness_percent'] is None for x in out))
    def test_missing_reference(self):
        x=m.analyze([row('A',1,0)])[0]
        self.assertEqual(x['repeats_missing_baseline'],1)
        self.assertIsNone(x['reliability_percent'])
    def test_conditions(self):
        x=m.analyze([row('A',0,0),row('A',0,255,'warm')])[0]
        self.assertEqual(x['reliability_by_condition']['warm'],0)
    def test_duplicate_rejected(self):
        with self.assertRaises(ValueError):m.analyze([row('A',0,0),row('A',0,0)])
    def test_challenges_matched(self):
        x=m.analyze([row('A',0,0,challenge=0),row('B',0,255,challenge=1)])[0]
        self.assertIsNone(x['uniqueness_percent'])
if __name__=='__main__':unittest.main()
