import { serve } from "https://deno.land/std@0.168.0/http/server.ts"
import { createClient } from "https://esm.sh/@supabase/supabase-js@2"
import { HmacSha256 } from "https://deno.land/std@0.160.0/hash/sha256.ts";

const WEBHOOK_SECRET = Deno.env.get('RAZORPAY_WEBHOOK_SECRET')

function timingSafeEqualString(a: string, b: string): boolean {
  if (a.length !== b.length) return false
  let mismatch = 0
  for (let i = 0; i < a.length; i++) {
    mismatch |= a.charCodeAt(i) ^ b.charCodeAt(i)
  }
  return mismatch === 0
}

serve(async (req) => {
  const signature = req.headers.get('x-razorpay-signature')
  const body = await req.text()

  if (!signature || !WEBHOOK_SECRET) {
    return new Response('Unauthorized', { status: 401 })
  }

  // Verify Webhook Signature (constant-time comparison)
  const expectedSignature = new HmacSha256(WEBHOOK_SECRET)
    .update(body)
    .toString();

  if (!timingSafeEqualString(expectedSignature.toLowerCase(), signature.toLowerCase())) {
    return new Response('Invalid Signature', { status: 401 })
  }

  let payload: Record<string, any>
  try {
    payload = JSON.parse(body)
  } catch {
    return new Response('Invalid JSON', { status: 400 })
  }

  const event = payload?.event
  const payment = payload?.payload?.payment?.entity
  const razorpayOrderId = payment?.order_id

  if (!razorpayOrderId) {
    // Acknowledge unrelated events cleanly so Razorpay does not retry needlessly.
    return new Response('ok', { status: 200 })
  }

  const supabaseAdmin = createClient(
    Deno.env.get('SUPABASE_URL') ?? '',
    Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? ''
  )

  try {
    // Map Razorpay events to our DB updates
    if (event === 'payment.captured') {
      const { data: payRecord } = await supabaseAdmin
        .from('payments')
        .select('order_id')
        .eq('razorpay_order_id', razorpayOrderId)
        .single()

      if (payRecord && payment?.id) {
        await supabaseAdmin.rpc('mark_payment_verified', {
          p_order_id: payRecord.order_id,
          p_razorpay_payment_id: payment.id,
          p_razorpay_signature: 'webhook', // Verified via x-razorpay-signature above
          p_status: 'PAID'
        })
      }
    } else if (event === 'payment.failed') {
      await supabaseAdmin
        .from('payments')
        .update({ status: 'FAILED' })
        .eq('razorpay_order_id', razorpayOrderId)
    }

    return new Response('ok', { status: 200 })
  } catch (error) {
    console.error('Webhook processing error:', error)
    return new Response('Internal Error', { status: 500 })
  }
})
