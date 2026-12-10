import SwiftUI
struct Plans: View {
    @ObservedObject var billing: BillingStore
    @State var selected: Plan?
    @State var cancelling = false
    @State var recovery = ""
    var body: some View {
        ScrollView {
            VStack(alignment:.leading, spacing:14) {
                Text(billing.preview ? "Checkout preview · No money is charged" : "Razorpay · " + billing.config.mode.capitalized).foregroundStyle(Color.muted)
                ForEach(Plan.allCases) { plan in
                    HStack {
                        VStack(alignment:.leading) {
                            Text(plan.title + "   ₹" + String(plan.rupees) + "/month").font(.title3.bold())
                            Text(plan.features).font(.callout)
                        }; Spacer()
                        Button(billing.tier == plan ? "Current plan" : "Choose") { selected = plan }
                            .disabled(billing.busy || billing.tier == plan || (!billing.preview && billing.subscription.map { !$0.closed && !($0.state == "created" && $0.plan == plan) } == true))
                    }.padding().background(Color.pale,in:RoundedRectangle(cornerRadius:10))
                }
                if let s = billing.subscription, !s.closed {
                    Text((s.plan?.title ?? "") + " · " + s.state + (s.stopping ? " · Renewal cancelled" : ""))
                    if s.until > 0 { Text("Access through " + Date(timeIntervalSince1970:Double(s.until)).formatted(date:.abbreviated,time:.shortened)) }
                    Button("Cancel subscription…") { cancelling = true }.disabled(s.stopping || billing.busy)
                }
                if billing.preview {
                    Button("Reset preview") { billing.storePreview(plan:nil); billing.message=nil }
                } else {
                    HStack {
                        Button("Refresh status") { Task { await billing.refresh() } }
                        Button("Copy recovery key") { billing.copyRecoveryKey() }
                    }
                    SecureField("Subscription recovery key",text:$recovery)
                    Button("Restore purchase") { Task { await billing.restore(recovery); recovery="" } }.disabled(recovery.isEmpty || billing.busy || billing.subscription.map { !$0.closed } == true)
                }
                if let m = billing.message { Text(m).foregroundStyle(Color.muted) }
            }.frame(maxWidth:.infinity,alignment:.leading)
        }.task { await billing.refresh(automatic:true) }
        .sheet(item:$selected) { p in
            VStack(alignment:.leading,spacing:16) {
                Text(p.title + " · ₹" + String(p.rupees) + "/month").font(.title2.bold())
                Text("Up to 12 monthly payments per authorization. Cancel renewal before the next charge.")
                if billing.preview {
                    Text("Local simulation. No payment details are collected.")
                    Button("Simulate success") { billing.storePreview(plan:p); billing.message="Preview activated."; selected=nil }
                    Button("Simulate failure") { billing.message="Preview payment failed. Your plan was not changed."; selected=nil }
                } else { Button("Continue to Razorpay") { selected=nil; Task { await billing.checkout(p) } } }
                Button("Close") { selected=nil }
            }.padding(26).frame(width:400)
        }
        .alert("Cancel subscription?",isPresented:$cancelling) {
            Button("Keep subscription",role:.cancel) {}
            Button("Confirm cancellation") { Task { await billing.cancel() } }
        } message: { Text("Previously paid access continues through its paid period.") }
    }
}
