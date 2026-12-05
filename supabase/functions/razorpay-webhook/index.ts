import { serve } from "https://deno.land/std@0.168.0/http/server.ts"
import { createClient } from "https://esm.sh/@supabase/supabase-js@2"
import { HmacSha256 } from "https://deno.land/std@0.160.0/hash/sha256.ts"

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
  const eventId = req.headers.get('x-razorpay-event-id')
  const body = await req.text()

  if (!signature || !WEBHOOK_SECRET) {
    return new Response('Unauthorized', { status: 401 })
  }

  const expectedSignature = new HmacSha256(WEBHOOK_SECRET)
    .update(body)
    .toString()

  if (!timingSafeEqualString(expectedSignature.toLowerCase(), signature.toLowerCase())) {
    return new Response('Invalid Signature', { status: 401 })
  }

  let payload: Record<string, any>
  try {
    payload = JSON.parse(body)
  } catch {
    return new Response('Invalid JSON', { status: 400 })
  }

  const supabaseAdmin = createClient(
    Deno.env.get('SUPABASE_URL') ?? '',
    Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? ''
  )

  const event = String(payload?.event ?? '')

  try {
    // Webhook replay idempotency via X-Razorpay-Event-ID
    if (eventId) {
      const { error: replayErr } = await supabaseAdmin
        .from('razorpay_webhook_events')
        .insert({ event_id: eventId, event_type: event, payload })
      if (replayErr && replayErr.code === '23505') {
        return new Response('ok', { status: 200 })
      }
    }

    const payment = payload?.payload?.payment?.entity
    const refund = payload?.payload?.refund?.entity
    const razorpayOrderId = payment?.order_id

    if (event === 'payment.captured' && razorpayOrderId && payment?.id) {
      // Check multi-outlet checkout_groups first
      const { data: groupRecord } = await supabaseAdmin
        .from('checkout_groups')
        .select('id')
        .eq('razorpay_order_id', razorpayOrderId)
        .maybeSingle()

      if (groupRecord) {
        await supabaseAdmin.rpc('mark_group_payment_verified', {
          p_checkout_group_id: groupRecord.id,
          p_razorpay_payment_id: payment.id,
          p_razorpay_signature: 'webhook',
          p_status: 'PAID',
        })
      } else {
        const { data: payRecord } = await supabaseAdmin
          .from('payments')
          .select('order_id')
          .eq('razorpay_order_id', razorpayOrderId)
          .maybeSingle()

        if (payRecord) {
          await supabaseAdmin.rpc('mark_payment_verified', {
            p_order_id: payRecord.order_id,
            p_razorpay_payment_id: payment.id,
            p_razorpay_signature: 'webhook',
            p_status: 'PAID',
          })
        }
      }
    } else if (event === 'payment.failed' && razorpayOrderId) {
      await supabaseAdmin
        .from('payments')
        .update({ status: 'FAILED', updated_at: new Date().toISOString() })
        .eq('razorpay_order_id', razorpayOrderId)

      await supabaseAdmin
        .from('checkout_groups')
        .update({ payment_status: 'FAILED', updated_at: new Date().toISOString() })
        .eq('razorpay_order_id', razorpayOrderId)
    } else if ((event === 'refund.processed' || event === 'refund.created' || event === 'refund.failed') && refund?.id) {
      const targetStatus =
        event === 'refund.processed' ? 'PROCESSED' :
        event === 'refund.failed' ? 'FAILED' : 'PROCESSING'

      const { data: refundRow } = await supabaseAdmin
        .from('refunds')
        .update({
          status: targetStatus,
          processed_at: targetStatus === 'PROCESSED' ? new Date().toISOString() : null,
        })
        .eq('razorpay_refund_id', refund.id)
        .select('order_id')
        .maybeSingle()

      if (refundRow && targetStatus === 'PROCESSED') {
        await supabaseAdmin
          .from('orders')
          .update({ payment_status: 'REFUNDED', updated_at: new Date().toISOString() })
          .eq('id', refundRow.order_id)
      }
    }

    return new Response('ok', { status: 200 })
  } catch (error) {
    console.error('Webhook processing error:', error)
    return new Response('Internal Error', { status: 500 })
  }
})
