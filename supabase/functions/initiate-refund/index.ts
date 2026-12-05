import { serve } from "https://deno.land/std@0.168.0/http/server.ts"
import { createClient } from "https://esm.sh/@supabase/supabase-js@2"

const RAZORPAY_KEY_ID = Deno.env.get('RAZORPAY_KEY_ID')
const RAZORPAY_KEY_SECRET = Deno.env.get('RAZORPAY_KEY_SECRET')

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
}

serve(async (req) => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders })
  }

  try {
    if (!RAZORPAY_KEY_ID || !RAZORPAY_KEY_SECRET) {
      return new Response(
        JSON.stringify({ error: 'Razorpay credentials are not configured on the server' }),
        { headers: { ...corsHeaders, 'Content-Type': 'application/json' }, status: 500 }
      )
    }

    const authHeader = req.headers.get('Authorization')
    if (!authHeader) throw new Error('Unauthorized')

    const supabaseClient = createClient(
      Deno.env.get('SUPABASE_URL') ?? '',
      Deno.env.get('SUPABASE_ANON_KEY') ?? '',
      { global: { headers: { Authorization: authHeader } } }
    )
    const supabaseAdmin = createClient(
      Deno.env.get('SUPABASE_URL') ?? '',
      Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? ''
    )

    const { data: { user }, error: authError } = await supabaseClient.auth.getUser()
    if (authError || !user) throw new Error('Unauthorized')

    const { order_id, reason } = await req.json()
    if (!order_id) throw new Error('order_id is required')

    // Verify permission: customer, owning vendor, or admin
    const { data: profile } = await supabaseAdmin
      .from('profiles')
      .select('role')
      .eq('id', user.id)
      .single()

    const { data: order, error: orderErr } = await supabaseAdmin
      .from('orders')
      .select('id, user_id, vendor_id, total, status, payment_status')
      .eq('id', order_id)
      .single()

    if (orderErr || !order) throw new Error('Order not found')
    const isAdmin = profile?.role === 'ADMIN'
    if (!isAdmin && order.user_id !== user.id && order.vendor_id !== user.id) {
      throw new Error('Unauthorized')
    }

    const { data: refundRow, error: refErr } = await supabaseAdmin
      .from('refunds')
      .select('*')
      .eq('order_id', order_id)
      .single()

    if (refErr || !refundRow) {
      throw new Error('No pending refund record found for order')
    }
    if (refundRow.status === 'PROCESSED' || refundRow.razorpay_refund_id) {
      return new Response(
        JSON.stringify({
          success: true,
          razorpay_refund_id: refundRow.razorpay_refund_id,
          status: refundRow.status,
        }),
        { headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
      )
    }

    if (!refundRow.razorpay_payment_id) {
      throw new Error('Missing Razorpay payment ID for refund')
    }

    const amountInPaise = Math.round(Number.parseFloat(String(refundRow.amount)) * 100)
    const auth = btoa(`${RAZORPAY_KEY_ID}:${RAZORPAY_KEY_SECRET}`)
    const rzpRes = await fetch(
      `https://api.razorpay.com/v1/payments/${encodeURIComponent(refundRow.razorpay_payment_id)}/refund`,
      {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          'Authorization': `Basic ${auth}`,
          'X-Razorpay-Idempotency-Key': refundRow.idempotency_key,
        },
        body: JSON.stringify({
          amount: amountInPaise,
          speed: 'normal',
          notes: {
            internal_order_id: order_id,
            reason: reason ?? refundRow.reason ?? 'Order cancellation',
          },
        }),
      }
    )

    const rzpJson = await rzpRes.json()
    if (!rzpRes.ok || !rzpJson.id) {
      await supabaseAdmin
        .from('refunds')
        .update({ status: 'FAILED' })
        .eq('id', refundRow.id)
      throw new Error(rzpJson?.error?.description ?? 'Razorpay refund failed')
    }

    const nextStatus = rzpJson.status === 'processed' ? 'PROCESSED' : 'PROCESSING'
    await supabaseAdmin
      .from('refunds')
      .update({
        razorpay_refund_id: rzpJson.id,
        status: nextStatus,
        processed_at: nextStatus === 'PROCESSED' ? new Date().toISOString() : null,
      })
      .eq('id', refundRow.id)

    if (nextStatus === 'PROCESSED') {
      await supabaseAdmin
        .from('orders')
        .update({ payment_status: 'REFUNDED', updated_at: new Date().toISOString() })
        .eq('id', order_id)
    }

    return new Response(
      JSON.stringify({
        success: true,
        razorpay_refund_id: rzpJson.id,
        status: nextStatus,
      }),
      { headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
    )
  } catch (error) {
    const message = error instanceof Error ? error.message : 'Refund initiation failed'
    return new Response(JSON.stringify({ error: message }), {
      headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      status: 400,
    })
  }
})
