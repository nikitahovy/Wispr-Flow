import Foundation

let check = Check()

testFnEdge(check)
testFnGesture(check)
testConfig(check)
testGroqRequests(check)
await testGroqClientNetwork(check)
await testFlowController(check)

let ok = check.report()
exit(ok ? 0 : 1)
