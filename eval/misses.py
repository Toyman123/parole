"""Shows what the shipped guard got wrong. Practice set only, so the test set stays unseen."""
import json, sys
s=sys.argv[1] if len(sys.argv)>1 else 'shipped'
c={x['id']:x for x in json.load(open('eval/cases.json'))}
for r in json.load(open('eval/results/dev.json')):
    x=c[r['id']]
    if r['system']==s and r['got']!=r['label'] and x['split']=='dev': print(x['day'],x['app'],'|',x['message'][:140],'| want',r['label'],'got',r['got'])
