import { serve } from "https://deno.land/std@0.168.0/http/server.ts"
import { createClient } from "https://esm.sh/@supabase/supabase-js@2"
import { HmacSha256 } from "https://deno.land/std@0.160.0/hash/sha256.ts"

const RAZORPAY_KEY_SECRET = Deno.env.get('RAZORPAY_KEY_SECRET')

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
}

function timingSafeEqualString(a: string, b: string): boolean {
  if (a.length !== b.length) return false
  let mismatch = 0
  for (let i = 0; i < a.length; i++) {
    mismatch |= a.charCodeAt(i) ^ b.charCodeAt(i)
  }
  return mismatch === 0
}

serve(async (req) => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders })
  }

  try {
    if (!RAZORPAY_KEY_SECRET) {
      return new Response(
        JSON.stringify({ error: 'Razorpay verification secret is not configured on the server' }),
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
    const razorpay_order_id = body?.razorpay_order_id as string | undefined
    const razorpay_payment_id = body?.razorpay_payment_id as string | undefined
    const razorpay_signature = body?.razorpay_signature as string | undefined
    const order_id = body?.order_id as string | undefined
    const checkout_group_id = body?.checkout_group_id as string | undefined

    if (!razorpay_order_id || !razorpay_payment_id || !razorpay_signature || (!order_id && !checkout_group_id)) {
      throw new Error('Missing verification parameters')
    }

    const expectedSignature = new HmacSha256(RAZORPAY_KEY_SECRET)
      .update(`${razorpay_order_id}|${razorpay_payment_id}`)
      .toString()

    const signatureValid = timingSafeEqualString(
      expectedSignature.toLowerCase(),
      String(razorpay_signature).toLowerCase()
    )

    if (checkout_group_id) {
      const { data: group, error: groupError } = await supabaseAdmin
        .from('checkout_groups')
        .select('id, user_id, razorpay_order_id')
        .eq('id', checkout_group_id)
        .single()

      if (groupError || !group) throw new Error('Checkout group not found')
      if (group.user_id !== user.id) throw new Error('Unauthorized')
      if (group.razorpay_order_id !== razorpay_order_id) throw new Error('Razorpay Order ID mismatch')

      if (!signatureValid) {
        await supabaseAdmin.rpc('mark_group_payment_verified', {
          p_checkout_group_id: checkout_group_id,
          p_razorpay_payment_id: razorpay_payment_id,
          p_razorpay_signature: razorpay_signature,
          p_status: 'FAILED',
        })
        throw new Error('Invalid payment signature')
      }

      const { error: rpcError } = await supabaseAdmin.rpc('mark_group_payment_verified', {
        p_checkout_group_id: checkout_group_id,
        p_razorpay_payment_id: razorpay_payment_id,
        p_razorpay_signature: razorpay_signature,
        p_status: 'PAID',
      })
      if (rpcError) throw rpcError

      return new Response(
        JSON.stringify({ success: true, message: 'Consolidated group payment verified' }),
        { headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
      )
    }

    // Single-order verification
    const { data: payment, error: payError } = await supabaseClient
      .from('payments')
      .select('razorpay_order_id, status')
      .eq('order_id', order_id!)
      .single()

    if (payError || !payment) throw new Error('Order not found')
    if (payment.razorpay_order_id !== razorpay_order_id) throw new Error('Razorpay Order ID mismatch')

    if (!signatureValid) {
      await supabaseAdmin.rpc('mark_payment_verified', {
        p_order_id: order_id,
        p_razorpay_payment_id: razorpay_payment_id,
        p_razorpay_signature: razorpay_signature,
        p_status: 'FAILED',
      })
      throw new Error('Invalid payment signature')
    }

    const { error: rpcError } = await supabaseAdmin.rpc('mark_payment_verified', {
      p_order_id: order_id,
      p_razorpay_payment_id: razorpay_payment_id,
      p_razorpay_signature: razorpay_signature,
      p_status: 'PAID',
    })
    if (rpcError) throw rpcError

    return new Response(
      JSON.stringify({ success: true, message: 'Payment verified' }),
      { headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
    )
  } catch (error) {
    const message = error instanceof Error ? error.message : 'Payment verification failed'
    return new Response(JSON.stringify({ error: message }), {
      headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      status: 400,
    })
  }
})
