import urllib.request,urllib.error,json,sys,base64
q=json.load(sys.stdin)
req=urllib.request.Request(q['url'],data=q['body'].encode() if q.get('body') else None,headers=q.get('headers',{}),method=q['method'])
try:r=urllib.request.urlopen(req,timeout=30)
except urllib.error.HTTPError as e:r=e
print(json.dumps({'status':r.status,'headers':dict(r.headers),'body':base64.b64encode(r.read()).decode()}))
