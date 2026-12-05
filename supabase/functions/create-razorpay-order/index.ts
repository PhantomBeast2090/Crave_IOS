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

    const body = await req.json()
    const order_id = body?.order_id as string | undefined
    const checkout_group_id = body?.checkout_group_id as string | undefined

    if (!order_id && !checkout_group_id) {
      throw new Error('order_id or checkout_group_id is required')
    }

    const auth = btoa(`${RAZORPAY_KEY_ID}:${RAZORPAY_KEY_SECRET}`)

    if (checkout_group_id) {
      // Multi-outlet consolidated payment against parent checkout_groups row
      const { data: group, error: groupError } = await supabaseAdmin
        .from('checkout_groups')
        .select('id, user_id, total, payment_status, razorpay_order_id')
        .eq('id', checkout_group_id)
        .single()

      if (groupError || !group) throw new Error('Checkout group not found')
      if (group.user_id !== user.id) throw new Error('Unauthorized access to checkout group')
      if (group.payment_status === 'PAID' || group.payment_status === 'CAPTURED') {
        throw new Error('Checkout group is already paid')
      }

      const amountInPaise = Math.round(Number.parseFloat(String(group.total)) * 100)
      if (!Number.isFinite(amountInPaise) || amountInPaise <= 0) {
        throw new Error('Invalid consolidated payment amount')
      }

      // Idempotent return if Razorpay order already minted
      if (group.razorpay_order_id) {
        return new Response(
          JSON.stringify({
            razorpay_order_id: group.razorpay_order_id,
            amount: amountInPaise,
            key_id: RAZORPAY_KEY_ID,
            currency: 'INR',
          }),
          { headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
        )
      }

      const response = await fetch('https://api.razorpay.com/v1/orders', {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          'Authorization': `Basic ${auth}`,
        },
        body: JSON.stringify({
          amount: amountInPaise,
          currency: 'INR',
          receipt: `grp_${checkout_group_id.slice(0, 32)}`,
          notes: {
            checkout_group_id,
            user_id: user.id,
          },
        }),
      })

      const rzpOrder = await response.json()
      if (!response.ok || !rzpOrder.id) {
        throw new Error(rzpOrder?.error?.description ?? 'Failed to create consolidated Razorpay order')
      }

      const { error: groupUpdateErr } = await supabaseAdmin
        .from('checkout_groups')
        .update({ razorpay_order_id: rzpOrder.id, updated_at: new Date().toISOString() })
        .eq('id', checkout_group_id)
      if (groupUpdateErr) throw groupUpdateErr

      const { error: payUpdateErr } = await supabaseAdmin
        .from('payments')
        .update({
          razorpay_order_id: rzpOrder.id,
          gateway_provider: 'RAZORPAY',
          status: 'CREATED',
          updated_at: new Date().toISOString(),
        })
        .eq('checkout_group_id', checkout_group_id)
      if (payUpdateErr) throw payUpdateErr

      return new Response(
        JSON.stringify({
          razorpay_order_id: rzpOrder.id,
          amount: amountInPaise,
          key_id: RAZORPAY_KEY_ID,
          currency: 'INR',
        }),
        { headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
      )
    }

    // Single-order payment flow (backward compatible + fixed admin RLS write + idempotency)
    const { data: payment, error: payError } = await supabaseAdmin
      .from('payments')
      .select('*, orders!inner(user_id, status, payment_status)')
      .eq('order_id', order_id!)
      .single()

    if (payError || !payment) throw new Error('Order/Payment not found or access denied')
    if (payment.orders.user_id !== user.id) throw new Error('Unauthorized access to order')
    if (payment.orders.payment_status === 'PAID' || payment.orders.payment_status === 'CAPTURED') {
      throw new Error('Order is already paid')
    }

    const parsedAmount = Number.parseFloat(String(payment.amount))
    const amountInPaise = Math.round(parsedAmount * 100)
    if (!Number.isFinite(amountInPaise) || amountInPaise <= 0) {
      throw new Error('Invalid order payment amount')
    }

    if (payment.razorpay_order_id && payment.status === 'CREATED') {
      return new Response(
        JSON.stringify({
          razorpay_order_id: payment.razorpay_order_id,
          amount: amountInPaise,
          key_id: RAZORPAY_KEY_ID,
          currency: 'INR',
        }),
        { headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
      )
    }

    const response = await fetch('https://api.razorpay.com/v1/orders', {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'Authorization': `Basic ${auth}`,
      },
      body: JSON.stringify({
        amount: amountInPaise,
        currency: 'INR',
        receipt: order_id,
        notes: {
          internal_order_id: order_id,
          user_id: user.id,
        },
      }),
    })

    const rzpOrder = await response.json()
    if (!response.ok || !rzpOrder.id) {
      throw new Error(rzpOrder?.error?.description ?? 'Failed to create Razorpay order')
    }

    const { error: updateError } = await supabaseAdmin
      .from('payments')
      .update({
        razorpay_order_id: rzpOrder.id,
        gateway_provider: 'RAZORPAY',
        status: 'CREATED',
        updated_at: new Date().toISOString(),
      })
      .eq('order_id', order_id!)

    if (updateError) throw updateError

    return new Response(
      JSON.stringify({
        razorpay_order_id: rzpOrder.id,
        amount: amountInPaise,
        key_id: RAZORPAY_KEY_ID,
        currency: 'INR',
      }),
      { headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
    )
  } catch (error) {
    const message = error instanceof Error ? error.message : 'Unable to create Razorpay order'
    return new Response(JSON.stringify({ error: message }), {
      headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      status: 400,
    })
  }
})
